{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE ScopedTypeVariables #-}

module Application
    ( assembleLLMContext
    , callGemma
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

import Control.Monad.Extra (mapMaybeM)
import Control.Monad.IO.Class (liftIO)
import Data.Aeson (object, (.=), Value, decode, (.:), (.:?), withObject)
import Data.Aeson.Types (parseMaybe, Parser)
import Network.HTTP.Client (responseTimeoutMicro)
import Network.HTTP.Simple
import qualified Data.Text as T
import qualified Data.Text.Lazy as TL
import qualified Data.Text.Lazy.Encoding as TLE
import Data.Time.Clock.POSIX (getPOSIXTime)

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

-- | Orchestrates the "Submit" workflow:
-- 1. Save current image as a version (with empty transcription).
-- 2. Assemble context (Project Context + Previous Version).
-- 3. Call LLM to transcribe.
-- 4. Create an entry in the Inbox for user review.
submitCanvas :: SubmitRequest -> AppM InboxEntry
submitCanvas req = do
    let cid = srCanvasId req
    let img = srImage req

    -- 1. Save current state as a version
    _ <- saveCanvasVersion cid img "" Nothing

    -- 2. Assemble context for iterative loop
    -- We pass the current image. If the frontend sends multiple, we'd handle them here.
    llmReq <- assembleLLMContext cid [img]

    -- 3. Trigger LLM call
    transcription <- callGemma llmReq

    -- 4. Create Inbox entry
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

-- | Wrapper for the simple /transcribe endpoint used by the prototype UI.
transcribeImage :: T.Text -> AppM TL.Text
transcribeImage base64Image = do
    let req = LLMRequest
                { llmImages = [base64Image]
                , llmProjectContext = ""
                , llmPreviousText = Nothing
                }
    callGemma req

-- | General-purpose LLM call supporting multi-image context and project metadata.
callGemma :: LLMRequest -> AppM TL.Text
callGemma request = liftIO $ do
    let
        -- Build the system prompt using project context
        sysPrompt = if T.null (llmProjectContext request)
                    then "Reasoning: high"
                    else "Reasoning: high\n\nProject Context:\n" <> llmProjectContext request

        -- Build the user prompt based on whether this is an iterative loop
        userPromptText = case (length (llmImages request), llmPreviousText request) of
            (n, Just prev) | n > 1 ->
                "You are receiving a 'Before' image of your previous answer and an 'After' image containing user edits. " <>
                "Please reconcile these edits (cross-outs, additions) and provide the updated final text. " <>
                "\n\nPrevious Transcription:\n" <> prev
            (n, _) | n > 1 ->
                "You are receiving multiple images of a canvas. Please synthesize them into a single transcription."
            _ ->
                "Decode the handwriting on this image and perform whatever prompt it requests."

        -- Map all base64 images into the LLM content array
        imageContents = map (\img -> object [ "type" .= ("image_url" :: T.Text), "image_url" .= object [ "url" .= img ] ])
                            (llmImages request)

        userContent = object [ "type" .= ("text" :: T.Text), "text" .= userPromptText ] : imageContents

        payload = object
          [ "model" .= ("mlx-community/gemma-4-31b-it-8bit" :: TL.Text)
          , "messages" .= [
                object [ "role" .= ("system" :: TL.Text), "content" .= sysPrompt ],
                object [ "role" .= ("user" :: TL.Text), "content" .= userContent ]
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
