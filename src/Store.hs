{-# LANGUAGE MultiParamTypeClasses #-}
{-# LANGUAGE FlexibleInstances #-}

module Store where

import Domain

-- | MonadScribeStore defines the interface for persisting and retrieving
-- the organizational hierarchy and version history of Scribe.
class Monad m => MonadScribeStore m where
    -- | Configuration Management
    loadConfig :: m ScribeConfig
    saveConfig :: ScribeConfig -> m ()

    -- | Notebooks
    loadNotebooks :: m [Notebook]
    saveNotebook :: Notebook -> m ()

    -- | Canvases
    loadCanvases :: NotebookId -> m [Canvas]
    loadCanvas :: CanvasId -> m (Maybe Canvas)
    saveCanvas :: Canvas -> m ()

    -- | Versions
    saveVersion :: CanvasVersion -> m ()
    loadLatestVersion :: CanvasId -> m (Maybe CanvasVersion)
    loadVersions :: CanvasId -> m [CanvasVersion]
    deleteOldestVersion :: CanvasId -> m ()
