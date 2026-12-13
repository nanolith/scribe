{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE ScopedTypeVariables #-}

module Application
    ( assembleLLMContext
    , createCanvas
    , createNotebook
    , getCanvases
    , getConfig
    , getInbox
    , getLatestCanvasVersion
    , getNotebooks
    , saveCanvasVersion
    , submitCanvas
    , transcribeImage
    , updateConfig
    , updateInboxStatus
    ) where

import Control.Monad.IO.Class (liftIO)
import Data.Aeson (object, (.=), Value, decode, (.:), (.:?), withObject)
import Data.Aeson.Types (parseMaybe, Parser)
import Network.HTTP.Client (responseTimeoutMicro)
import Network.HTTP.Simple
import qualified Data.Text as T
import qualified Data.Text.Lazy as TL
import qualified Data.Text.Lazy.Encoding as TLE
import Data.Time.Clock.POSIX (getPOSIXTime)
import Data.Maybe (mapMaybe)

import App
import Store
import Domain

-- | Fetches the current system configuration.
getConfig :: AppM ScribeConfig
getConfig = loadConfig

-- | Updates the system configuration.
updateConfig :: ScribeConfig -> AppM ()
updateConfig cfg = saveConfig cfg

-- | Retrieves all available notebooks.
getNotebooks :: AppM [Notebook]
getNotebooks = loadNotebooks

-- | Retrieves all canvases belonging to a specific notebook.
getCanvases :: NotebookId -> AppM [Canvas]
getCanvases nid = loadCanvases nid

-- | Retrieves the latest version (image and transcription) of a specific canvas.
getLatestCanvasVersion :: CanvasId -> AppM (Maybe CanvasVersion)
getLatestCanvasVersion cid = loadLatestVersion cid

-- | Creates a new notebook in the store.
createNotebook :: Notebook -> AppM Notebook
createNotebook notebook = do
    saveNotebook notebook
    return notebook

-- | Creates a new canvas in the store.
createCanvas :: Canvas -> AppM Canvas
createCanvas canvas = do
    saveCanvas canvas
    return canvas

-- | Saves a new snapshot to the canvas version history.
saveCanvasVersion :: CanvasId -> T.Text -> T.Text -> Maybe CodeMapping -> AppM CanvasVersion
saveCanvasVersion cid img txt mapping = do
    latest <- loadLatestVersion cid
    let newVid = case latest of
                   Just v  -> succ (versionId v)
                   Nothing -> VersionId 1
    let version = CanvasVersion newVid cid img txt mapping
    saveVersion version
    return version

-- | Assembles the full context for an LLM request.
-- Traverses: Canvas -> Notebook -> Projects -> Context
-- Also retrieves the most recent transcription for the canvas.
assembleLLMContext :: CanvasId -> [T.Text] -> AppM LLMRequest
assembleLLMContext cid images = do
    -- 1. Resolve Project Context
    mCanvas <- loadCanvas cid
    projectCtx <- case mCanvas of
        Nothing -> return ""
        Just canvas -> do
            mNotebook <- loadNotebook (canvasNotebookId canvas)
            case mNotebook of
                Nothing -> return ""
                Just notebook -> do
                    -- A notebook can be linked to multiple projects
                    projects <- mapMaybeM loadProject (notebookProjectIds notebook)
                    return $ T.intercalate "\n" (map projectContext projects)

    -- 2. Resolve Previous Transcription
    mLatestVersion <- loadLatestVersion cid
    let prevText = versionTranscription <$> mLatestVersion

    return $ LLMRequest
        { llmImages         = images
        , llmProjectContext = projectCtx
        , llmPreviousText    = prevText
        }

-- | Helper for mapping monadic actions
mapMaybeM :: Monad m => (a -> m (Maybe b)) -> [a] -> m [b]
mapMaybeM f xs = do
    res <- mapM f xs
    return $ mapMaybe id res

-- | Orchestrates the "Submit" workflow:
-- 1. Save current image as a version (with empty transcription).
-- 2. Call LLM to transcribe.
-- 3. Create an entry in the Inbox for user review.
submitCanvas :: SubmitRequest -> AppM InboxEntry
submitCanvas req = do
    let cid = srCanvasId req
    let img = srImage req

    -- 1. Save current state as a version
    _ <- saveCanvasVersion cid img "" Nothing

    -- 2. Trigger LLM call
    transcription <- transcribeImage img

    -- 3. Create Inbox entry
    now <- liftIO getPOSIXTime
    let iid = InboxId $ T.pack $ show (round now :: Integer)
    let entry = InboxEntry iid cid transcription Pending
    saveInboxEntry entry
    return entry

-- | Retrieves all pending LLM responses.
getInbox :: AppM [InboxEntry]
getInbox = loadInboxEntries

-- | Updates the status of an inbox entry.
updateInboxStatus :: InboxId -> InboxStatus -> AppM ()
updateInboxStatus iid status = do
    entries <- loadInboxEntries
    case filter (\e -> inboxId e == iid) entries of
        (e:_) -> saveInboxEntry e { inboxStatus = status }
        []    -> return ()

-- | Orchestrates the transcription of a base64 image via the LLM.
transcribeImage :: T.Text -> AppM TL.Text
transcribeImage base64Image = liftIO $ do
    let payload = object
          [ "model" .= ("mlx-community/gemma-4-31b-it-8bit" :: TL.Text)
          , "messages" .= [
                object [ "role" .= ("system" :: TL.Text), "content" .= ("Reasoning: high" :: TL.Text) ],
                object [
                    "role" .= ("user" :: TL.Text),
                    "content" .= [
                        object [ "type" .= ("text" :: TL.Text), "text" .= ("Decode the handwriting on this image and perform whatever prompt it requests." :: TL.Text) ],
                        object [ "type" .= ("image_url" :: TL.Text), "image_url" .= object [ "url" .= base64Image ] ]
                    ]
                ]
            ]
          , "chat_template_kwargs" .= object [ "enable_thinking" .= True ]
          , "temperature" .= (1.0 :: Double)
          , "top_p" .= (0.95 :: Double)
          , "stream" .= False
          , "max_tokens" .= (262144 :: Int)
          ]

    let req = setRequestBodyJSON payload
                $ setRequestMethod "POST"
                $ setRequestResponseTimeout (responseTimeoutMicro 300000000)
                $ "http://10.10.1.201:8080/v1/chat/completions"

    response <- httpLBS req
    let responseBody = getResponseBody response

    case decode responseBody of
        Just (val :: Value) ->
            let result = parseMaybe extractResponse val
            in return $ maybe (TLE.decodeUtf8 responseBody) id result
        Nothing ->
            return $ TLE.decodeUtf8 responseBody

-- Internal helper for parsing LLM response
extractResponse :: Value -> Parser TL.Text
extractResponse = withObject "root" $ \obj -> do
    choices <- obj .: "choices"
    case choices of
        (firstChoice:_) -> parseChoice firstChoice
        []              -> fail "No choices returned"
  where
    parseChoice = withObject "choice" $ \cObj -> do
        msg <- cObj .: "message"
        parseMessage msg

    parseMessage = withObject "message" $ \mObj -> do
        reasoning <- mObj .:? "reasoning"
        content   <- mObj .:? "content"
        return $ case (reasoning, content) of
            (Just r, Just c)   -> "🤔 Thinking:\n" <> r <> "\n\n✨ Answer:\n" <> c
            (Nothing, Just c)  -> c
            (Just r, Nothing)  -> "🤔 Thinking:\n" <> r
            (Nothing, Nothing) -> "No content returned from model."
