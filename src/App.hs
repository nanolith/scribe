{-# LANGUAGE GeneralizedNewtypeDeriving #-}
{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE MultiParamTypeClasses #-}

module App
    ( AppConfig(..)
    , AppM
    , runAppM
    ) where

import Control.Monad.Reader
import Control.Concurrent.STM
import Store
import InMemoryStore

data AppConfig = AppConfig
  { storeTVar :: TVar StoreState
  }

newtype AppM a = AppM
  { unAppM :: ReaderT AppConfig IO a
  } deriving (Functor, Applicative, Monad, MonadIO, MonadReader AppConfig)

runAppM :: AppConfig -> AppM a -> IO a
runAppM appCfg action = runReaderT (unAppM action) appCfg

instance MonadScribeStore AppM where
    loadConfig = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar loadConfig

    saveConfig cfg = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (saveConfig cfg)

    loadProjects = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar loadProjects

    saveProject project = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (saveProject project)

    loadProject pid = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (loadProject pid)

    loadNotebooks = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar loadNotebooks

    loadNotebook nid = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (loadNotebook nid)

    saveNotebook notebook = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (saveNotebook notebook)

    loadCanvases nid = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (loadCanvases nid)

    loadCanvas cid = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (loadCanvas cid)

    saveCanvas canvas = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (saveCanvas canvas)

    saveVersion version = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (saveVersion version)

    loadLatestVersion cid = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (loadLatestVersion cid)

    loadVersions cid = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (loadVersions cid)

    deleteOldestVersion cid = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (deleteOldestVersion cid)

    saveInboxEntry entry = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (saveInboxEntry entry)

    loadInboxEntries = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar loadInboxEntries

    deleteInboxEntry iid = do
        tvar <- asks storeTVar
        liftIO $ runInMemoryStore tvar (deleteInboxEntry iid)
