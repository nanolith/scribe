{-# LANGUAGE OverloadedStrings #-}

import Control.Concurrent.STM (newTVarIO)
import Web.Scotty
import qualified Data.Text.Lazy.IO as TLIO
import qualified Data.Text.Lazy as TL
import qualified Data.Text.Lazy.Encoding as TLE

import App
import InMemoryStore
import Application
import Domain
  ( Canvas(..)
  , CanvasId(..)
  , CreateCanvasRequest(..)
  , NotebookId(..)
  , VersionRequest(..)
  , SubmitRequest(..))

main :: IO ()
main = do
  canvasPage <- TLIO.readFile "assets/index.html"

  -- Initialize State
  sTVar <- newTVarIO initStoreState
  let appCfg = AppConfig sTVar

  scotty 3000 $ do
    get "/" $ do
      setHeader "Content-Type" "text/html; charset=utf-8"
      html canvasPage

    get "/config" $ do
      cfg <- liftIO $ runAppM appCfg getConfig
      json cfg

    patch "/config" $ do
      cfg <- jsonData
      liftIO $ runAppM appCfg (updateConfig cfg)
      json cfg

    get "/notebooks" $ do
      nbooks <- liftIO $ runAppM appCfg getNotebooks
      json nbooks

    post "/notebooks" $ do
      notebook <- jsonData
      created <- liftIO $ runAppM appCfg (createNotebook notebook)
      json created

    get "/notebooks/:id/canvases" $ do
      nid <- pathParam "id"
      let notebookId = NotebookId nid
      cvs <- liftIO $ runAppM appCfg (getCanvases notebookId)
      json cvs

    post "/notebooks/:id/canvases" $ do
      nid <- pathParam "id"
      let notebookId = NotebookId nid
      req <- jsonData :: ActionM CreateCanvasRequest
      let canvas = Canvas
            { canvasId = ccrId req
            , canvasNotebookId = notebookId
            , canvasName = ccrName req
            }
      created <- liftIO $ runAppM appCfg (createCanvas canvas)
      json created

    get "/canvas/:id/version" $ do
      cid <- pathParam "id"
      let cId = CanvasId cid
      version <- liftIO $ runAppM appCfg (getLatestCanvasVersion cId)
      json version

    post "/canvas/:id/version" $ do
      cid <- pathParam "id"
      let cId = CanvasId cid
      req <- jsonData :: ActionM VersionRequest
      version <- liftIO $ runAppM appCfg (saveCanvasVersion cId (vrImage req) (vrTranscription req) (vrMapping req))
      json version

    post "/canvas/submit" $ do
      req <- jsonData :: ActionM SubmitRequest
      entry <- liftIO $ runAppM appCfg (submitCanvas req)
      json entry

    get "/inbox" $ do
      entries <- liftIO $ runAppM appCfg getInbox
      json entries

    post "/transcribe" $ do
      b64ImageBS <- body
      -- Convert Lazy ByteString -> Lazy Text -> Strict Text
      let b64ImageText = TL.toStrict $ TLE.decodeUtf8 b64ImageBS
      transcribed <- liftIO $ runAppM appCfg (transcribeImage b64ImageText)
      -- Convert strict result back to lazy text for Scotty
      text (TL.fromStrict transcribed)
