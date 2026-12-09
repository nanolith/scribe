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

-- | The internal state of the in-memory database
data StoreState = StoreState
  { notebooks :: Map NotebookId Notebook
  , canvases  :: Map CanvasId Canvas
  } deriving (Show)

-- | Initial empty state
initStoreState :: StoreState
initStoreState = StoreState Map.empty Map.empty

-- | The Monad wrapper for the In-Memory store.
-- It uses ReaderT to pass around the TVar containing our state.
newtype InMemoryStoreM a = InMemoryStoreM
  { unInMemoryStoreM :: ReaderT (TVar StoreState) IO a
  } deriving (Functor, Applicative, Monad, MonadIO, MonadReader (TVar StoreState))

-- | Implementation of the Store interface for the in-memory backend.
instance MonadScribeStore InMemoryStoreM where
    loadNotebooks = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ Map.elems (notebooks state)

    saveNotebook notebook = do
        tvar <- ask
        liftIO $ atomically $ modifyTVar' tvar $ \s ->
            s { notebooks = Map.insert (notebookId notebook) notebook (notebooks s) }

    loadCanvases nid = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        -- Filter all canvases to find those belonging to the requested notebook
        return $ filter (\c -> canvasNotebookId c == nid) (Map.elems (canvases state))

    loadCanvas cid = do
        tvar <- ask
        state <- liftIO $ readTVarIO tvar
        return $ Map.lookup cid (canvases state)

    saveCanvas canvas = do
        tvar <- ask
        liftIO $ atomically $ modifyTVar' tvar $ \s ->
            s { canvases = Map.insert (canvasId canvas) canvas (canvases s) }

-- | Helper to execute an InMemoryStoreM action given a TVar of the state.
runInMemoryStore :: TVar StoreState -> InMemoryStoreM a -> IO a
runInMemoryStore tvar action = runReaderT (unInMemoryStoreM action) tvar
