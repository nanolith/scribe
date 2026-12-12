{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE GeneralizedNewtypeDeriving #-}

module Domain where

import GHC.Generics (Generic)
import Data.Text (Text)
import qualified Data.Text.Lazy as TL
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
newtype InboxId    =
  InboxId Text    deriving (Show, Eq, Ord, Generic, ToJSON, FromJSON)

-- | Global application configuration
data ScribeConfig = ScribeConfig
  { maxCanvasVersions :: Int
  } deriving (Show, Eq, Generic)

instance ToJSON ScribeConfig
instance FromJSON ScribeConfig

-- | The highest level of organization.
data Project = Project
  { projectId      :: ProjectId
  , projectName    :: Text
  , projectContext :: Text
  } deriving (Show, Eq, Generic)

instance ToJSON Project
instance FromJSON Project

-- | A thematic collection of canvases.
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
  , versionImage         :: Text
  , versionTranscription :: Text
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

-- | Request object for submitting a canvas for transcription.
data SubmitRequest = SubmitRequest
  { srCanvasId :: CanvasId
  , srImage    :: Text
  } deriving (Show, Eq, Generic)

instance ToJSON SubmitRequest
instance FromJSON SubmitRequest

-- | Links a transcription block to a specific file and line range.
data CodeMapping = CodeMapping
  { mappingFilePath  :: Text
  , mappingStartLine :: Int
  , mappingEndLine   :: Int
  } deriving (Show, Eq, Generic)

instance ToJSON CodeMapping
instance FromJSON CodeMapping

-- | Inbox for LLM responses.
data InboxStatus = Pending | Accepted | Rejected
  deriving (Show, Eq, Generic)

instance ToJSON InboxStatus
instance FromJSON InboxStatus

data InboxEntry = InboxEntry
  { inboxId            :: InboxId
  , inboxCanvasId      :: CanvasId
  , inboxTranscription :: TL.Text
  , inboxStatus        :: InboxStatus
  } deriving (Show, Eq, Generic)

instance ToJSON InboxEntry
instance FromJSON InboxEntry
