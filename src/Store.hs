{-# LANGUAGE MultiParamTypeClasses #-}
{-# LANGUAGE FlexibleInstances #-}

module Store where

import Domain

-- | MonadScribeStore defines the interface for persisting and retrieving
-- the organizational hierarchy of Scribe.
-- This allows the application to remain agnostic of the underlying
-- database implementation.
class Monad m => MonadScribeStore m where
    -- | Retrieve all notebooks across all projects.
    loadNotebooks :: m [Notebook]

    -- | Persist a new notebook or update an existing one.
    saveNotebook :: Notebook -> m ()

    -- | Retrieve all canvases belonging to a specific notebook.
    loadCanvases :: NotebookId -> m [Canvas]

    -- | Retrieve a specific canvas by its ID.
    -- Returns Nothing if the canvas is not found.
    loadCanvas :: CanvasId -> m (Maybe Canvas)

    -- | Persist a new canvas or update an existing one.
    saveCanvas :: Canvas -> m ()
