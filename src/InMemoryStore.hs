{-# LANGUAGE GeneralizedNewtypeDeriving #-}
{-# LANGUAGE FlexibleInstances #-}
{-# LANGUAGE MultiParamTypeClasses #-}

module InMemoryStore
    ( InMemoryStoreM
    , StoreState(..)
    , initStoreState
    , runInMemoryStore
    ) where

import Domain
import Store

import Control.Concurrent.STM
import Control.Monad.Reader
import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map
import Data.List (sortOn)
import Data.Maybe (listToMaybe)

-- | The internal state of the in-memory database
data StoreState = StoreState
  { config    :: ScribeConfig
  , projects  :: Map ProjectId Project
  , notebooks :: Map NotebookId Notebook
  , canvases  :: Map CanvasId Canvas
  , versions  :: Map CanvasId [CanvasVersion]
  , inbox     :: Map InboxId InboxEntry
  } deriving (Show)

-- | Initial empty state
initStoreState :: StoreState
initStoreState = StoreState
    (ScribeConfig 10) -- Default N = 10
    Map.empty
    Map.empty
    Map.empty
    Map.empty
    Map.empty

-- | The Monad wrapper for the In-Memory store.
newtype InMemoryStoreM a = InMemoryStoreM
  { unInMemoryStoreM :: ReaderT (TVar StoreState) IO a
  } deriving (Functor, Applicative, Monad, MonadIO, MonadReader (TVar StoreState))

instance MonadScribeStore InMemoryStoreM where
    loadConfig = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ config state

    saveConfig cfg = do
        tvar <- ask
        liftIO $ atomically $ modifyTVar' tvar $ \s -> s { config = cfg }

    loadProjects = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ Map.elems (projects state)

    saveProject project = do
        tvar <- ask
        liftIO $ atomically $ modifyTVar' tvar $ \s ->
            s { projects = Map.insert (projectId project) project (projects s) }

    loadProject pid = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ Map.lookup pid (projects state)

    loadNotebooks = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ Map.elems (notebooks state)

    loadNotebook nid = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ Map.lookup nid (notebooks state)

    saveNotebook notebook = do
        tvar <- ask
        liftIO $ atomically $ modifyTVar' tvar $ \s ->
            s { notebooks = Map.insert (notebookId notebook) notebook (notebooks s) }

    loadCanvases nid = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ filter (\c -> canvasNotebookId c == nid) (Map.elems (canvases state))

    loadCanvas cid = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ Map.lookup cid (canvases state)

    saveCanvas canvas = do
        tvar <- ask
        liftIO $ atomically $ modifyTVar' tvar $ \s ->
            s { canvases = Map.insert (canvasId canvas) canvas (canvases s) }

    saveVersion version = do
        tvar <- ask
        liftIO $ atomically $ do
            state <- readTVar tvar
            let cid = versionCanvasId version
            let currentVersions = Map.findWithDefault [] cid (versions state)
            let updatedVersions = version : currentVersions

            -- Apply retention policy immediately
            let limit = maxCanvasVersions (config state)
            let prunedVersions = if length updatedVersions > limit
                                 then drop 1 (sortOn versionId updatedVersions)
                                 else updatedVersions

            modifyTVar' tvar $ \s ->
                s { versions = Map.insert cid prunedVersions (versions s) }

    loadLatestVersion cid = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        let vs = Map.findWithDefault [] cid (versions state)
        return $ listToMaybe $ reverse $ sortOn versionId vs

    loadVersions cid = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ Map.findWithDefault [] cid (versions state)

    deleteOldestVersion cid = do
        tvar <- ask
        liftIO $ atomically $ modifyTVar' tvar $ \s ->
            let vs = Map.findWithDefault [] cid (versions s)
            in case sortOn versionId vs of
                (_:rest) -> s { versions = Map.insert cid rest (versions s) }
                []       -> s

    saveInboxEntry entry = do
        tvar <- ask
        liftIO $ atomically $ modifyTVar' tvar $ \s ->
            s { inbox = Map.insert (inboxId entry) entry (inbox s) }

    loadInboxEntries = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ Map.elems (inbox state)

    deleteInboxEntry iid = do
        tvar <- ask
        liftIO $ atomically $ modifyTVar' tvar $ \s ->
            s { inbox = Map.delete iid (inbox s) }

runInMemoryStore :: TVar StoreState -> InMemoryStoreM a -> IO a
runInMemoryStore tvar action = runReaderT (unInMemoryStoreM action) tvar
