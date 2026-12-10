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
-- REMOVED: import Domain (Redundant)

-- | Global application configuration and environment.
data AppConfig = AppConfig
  { storeTVar :: TVar StoreState
  }

-- | The primary application monad stack.
newtype AppM a = AppM
  { unAppM :: ReaderT AppConfig IO a
  } deriving (Functor, Applicative, Monad, MonadIO, MonadReader AppConfig)

-- | Execution function for the AppM stack.
-- RENAMED: 'config' to 'appCfg' to avoid shadowing InMemoryStore.config
runAppM :: AppConfig -> AppM a -> IO a
runAppM appCfg action = runReaderT (unAppM action) appCfg

-- | Implementation of the Store interface for the App stack.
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
