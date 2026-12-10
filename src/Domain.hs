{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE GeneralizedNewtypeDeriving #-}

module Domain where

import GHC.Generics (Generic)
import Data.Text (Text)
import Data.Aeson (ToJSON, FromJSON)

-- | Unique Identifiers for domain entities
newtype ProjectId  =
  ProjectId Text  deriving (Show, Eq, Ord, Generic, ToJSON, FromJSON)
newtype NotebookId =
  NotebookId Text deriving (Show, Eq, Ord, Generic, ToJSON, FromJSON)
newtype CanvasId   =
  CanvasId Text   deriving (Show, Eq, Ord, Generic, ToJSON, FromJSON)
newtype VersionId  =
  VersionId Int   deriving (Show, Eq, Ord, Generic, ToJSON, FromJSON, Enum)

-- | Global application configuration
data ScribeConfig = ScribeConfig
  { maxCanvasVersions :: Int
  } deriving (Show, Eq, Generic)

instance ToJSON ScribeConfig
instance FromJSON ScribeConfig

-- | The highest level of organization.
-- Defines the "Domain Context" (e.g., "iOS App Development").
data Project = Project
  { projectId      :: ProjectId
  , projectName    :: Text
  , projectContext :: Text -- System prompt or domain instructions
  } deriving (Show, Eq, Generic)

instance ToJSON Project
instance FromJSON Project

-- | A thematic collection of canvases.
-- Linked to projects via a many-to-many relationship.
data Notebook = Notebook
  { notebookId         :: NotebookId
  , notebookName       :: Text
  , notebookProjectIds :: [ProjectId]
  } deriving (Show, Eq, Generic)

instance ToJSON Notebook
instance FromJSON Notebook

-- | An individual drawing surface belonging to a notebook.
data Canvas = Canvas
  { canvasId         :: CanvasId
  , canvasNotebookId :: NotebookId
  , canvasName       :: Text
  } deriving (Show, Eq, Generic)

instance ToJSON Canvas
instance FromJSON Canvas

-- | A specific snapshot of a canvas at a point in time.
data CanvasVersion = CanvasVersion
  { versionId            :: VersionId
  , versionCanvasId      :: CanvasId
  , versionImage         :: Text           -- Changed from ByteString to Text (Base64/URI)
  , versionTranscription :: Text           -- The LLM's decoded text
  , versionCodeMapping   :: Maybe CodeMapping
  } deriving (Show, Eq, Generic)

instance ToJSON CanvasVersion
instance FromJSON CanvasVersion

-- | Request object for creating a new version.
data VersionRequest = VersionRequest
  { vrImage         :: Text
  , vrTranscription :: Text
  , vrMapping       :: Maybe CodeMapping
  } deriving (Show, Eq, Generic)

instance ToJSON VersionRequest
instance FromJSON VersionRequest

-- | Links a transcription block to a specific file and line range in a source
-- project.
data CodeMapping = CodeMapping
  { mappingFilePath  :: Text
  , mappingStartLine :: Int
  , mappingEndLine   :: Int
  } deriving (Show, Eq, Generic)

instance ToJSON CodeMapping
instance FromJSON CodeMapping
