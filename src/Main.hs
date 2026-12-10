{-# LANGUAGE OverloadedStrings #-}

import Control.Concurrent.STM (newTVarIO)
import Web.Scotty
import qualified Data.Text.Lazy.IO as TLIO

import App
import InMemoryStore
import Application
import Domain (NotebookId(..))

main :: IO ()
main = do
  canvasPage <- TLIO.readFile "assets/index.html"

  -- Initialize State
  sTVar <- newTVarIO initStoreState
  let appCfg = AppConfig sTVar

  scotty 3000 $ do
    get "/" $ do
      setHeader "Content-Type" "text/html"
      html canvasPage

    get "/config" $ do
      cfg <- liftIO $ runAppM appCfg getConfig
      json cfg

    patch "/config" $ do
      cfg <- jsonData
      liftIO $ runAppM appCfg (updateConfig cfg)
      json cfg -- Return the updated config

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

    post "/transcribe" $ do
      b64Image <- body
      transcribed <- liftIO $ runAppM appCfg (transcribeImage b64Image)
      text transcribed
