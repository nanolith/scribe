# Design Document: Scribe Evolution

## 1. Executive Summary
**Scribe** is evolving from a simple handwriting-to-text prototype into a sophisticated cognitive workspace. The goal is to create a system where users can brainstorm, iterate, and refine ideas using a hybrid of handwritten input and LLM-driven synthesis.

The core of the system shifts from a "single-canvas" tool to a hierarchical organization of **Projects**, **Notebooks**, and **Canvases**. To make this a professional tool for developers, Scribe now includes an **Iterative Rasterization Loop** for visual editing, a **Code Synchronization Engine** for pushing changes to version control, and a **CI/CD Feedback Gateway** for importing technical errors as handwriting prompts.

---

## 2. System Architecture

### 2.1 High-Level Overview
The system follows a Client-Server architecture:
- **Frontend:** A rich web application (JS/elm) managing layered canvases and the Inbox state.
- **Backend:** A Haskell-based API managing business logic, project hierarchies, and LLM orchestration.
- **Database:** PostgreSQL for relational data (projects, notebooks, mappings to source code).
- **Storage:** Object store (Local) for rasterized canvas snapshots.
- **Integrations:**
    - **VCS Provider:** Integration with Git (GitHub/GitLab) for code commits.
    - **CI Gateway:** Webhook listeners for build system feedback.

### 2.2 The Data Hierarchy
The system utilizes a many-to-many relationship model to allow flexibility in how ideas are organized across different technical domains.

*   **Project:** The highest level of organization. Defines the "Domain Context" (e.g., "iOS App Development").
*   **Notebook:** A thematic collection of canvases. A notebook can be associated with one or more projects.
*   **Canvas:** An individual drawing surface (a "Page"). Each canvas belongs to one notebook.
*   **Canvas State (Version):** A snapshot containing the raster image, the transcription, and an optional **Code Mapping**.
    - Versions are identified by monotonically incrementing integers.
    - To prevent database bloat, a configurable limit $N$ (defined in `ScribeConfig`) is enforced per canvas. When the version count exceeds $N$, the oldest version (lowest ID) is automatically reaped.

**Relationship Map:**
`Project` $\leftarrow(M:N)\rightarrow$ `Notebook` $\rightarrow(1:N)\rightarrow$ `Canvas` $\rightarrow(1:N)\rightarrow$ `Version` $\rightarrow(1:1)\rightarrow$ `CodeMapping`

---

## 3. Functional Specifications

### 3.1 The "Inbox" System
LLM responses are treated as "Proposed Changes" rather than final text.

- **Asynchronous Processing:** Requests are queued; users continue working while the LLM processes.
- **The Inbox View:** A centralized dashboard aggregating responses from all notebooks.
- **Review Workflow:**
    - **Accept:** Commits changes to the canvas transcription. This creates a new `CanvasVersion`. If a `CodeMapping` exists, this triggers the **Code Synchronization Engine**.
    - **Reject:** Discards the suggestion.
    - **Refine:** Sends the result back to the LLM with additional handwritten or typed instructions.

### 3.2 The Iterative Rasterization Loop (Editing Mechanism)
Instead of traditional text cursors, editing is handled visually:
1. **Capture:** User writes on Canvas A $\rightarrow$ LLM transcribes.
2. **Save:** The system saves a `CanvasVersion` (Image + Transcription).
3. **Rasterize:** The system flattens that version into a read-only background image.
4. **Overlay:** This image becomes the background for the next interaction on Canvas A.
5. **Correct:** The user strikes through text or writes corrections.
6. **Recursive Prompt:** The LLM receives: (Previous Version Image + New Overlays + Previous Transcription).
7. **Result:** An updated transcription is sent to the **Inbox**.

### 3.3 Project Contexts & RAG
Projects influence LLM behavior via:
- **System Prompts:** Domain-specific instructions (e.g., "You are an expert C engineer").
- **RAG (Retrieval-Augmented Generation):** The backend indexes the linked source code project. When a user asks a question on a canvas, the system injects relevant code snippets into the LLM context.

### 3.4 Code Synchronization Engine (Scribe $\rightarrow$ Code)
To incorporate notebook changes into a source code project:
- **Mapping:** Users can link a canvas or a specific transcription block to a file path and line number in the linked project.
- **The "Commit" Action:** When an LLM suggestion is `Accepted` in the Inbox, if it is mapped to code, Scribe generates a `diff`.
- **Execution:** Scribe creates a new Git branch and pushes the change as a Pull Request (PR) or applies the patch directly to a local development branch.

### 3.5 CI/CD Feedback Gateway (Code $\rightarrow$ Scribe)
To bring build/test failures back to the user:
- **Webhook Ingest:** Scribe exposes an endpoint for CI tools (e.g., GitHub Actions).
- **Feedback Generation:** When a build fails, the CI tool sends the error log and the failing file/line to Scribe.
- **Automated Canvas Creation:** Scribe automatically creates a "Feedback Canvas" in the project's active notebook.
    - The canvas displays the failing code snippet as a background raster image.
    - An LLM-generated "Hint" is written as an annotation.
- **User Loop:** The user hand-writes a fix directly over the failing code on the canvas $\rightarrow$ triggers the Iterative Rasterization Loop $\rightarrow$ pushes the fix back to code via the Sync Engine.

### 3.6 Canvas Management
Users must be able to organize their thoughts across multiple pages within a single notebook.
- **Page Creation:** Users can add a new blank `Canvas` metadata record to the currently active notebook.
- **Page Selection:** Users can browse a list of all canvases within a notebook. Selecting a canvas triggers a load of its most recent `CanvasVersion` (raster image and transcription).
- **Persistence:** "Saving" a page consists of creating a new `CanvasVersion` snapshot. The system automatically prunes versions older than the configured limit $N$.

---

## 4. Technical Design

### 4.1 API Endpoints
| Endpoint | Method | Description |
| :--- | :--- | :--- |
| `/config` | `GET/PATCH` | View or update system configuration (e.g., `maxCanvasVersions`). |
| `/projects` | `GET/POST` | Manage projects and linked VCS repositories. |
| `/projects/:id/notebooks` | `GET/POST` | List/Create notebooks linked to a project. |
| `/notebooks/:id/canvases` | `GET` | List all canvas pages belonging to a specific notebook. |
| `/notebooks/:id/canvases` | `POST` | Create a new blank canvas page (metadata only). |
| `/canvas/:id/version` | `GET` | Retrieve the latest `CanvasVersion` (image + text). |
| `/canvas/:id/version` | `POST` | Save a new snapshot (image + transcription). |
| `/canvas/:id/snapshot` | `POST` | Upload image $\rightarrow$ Trigger LLM $\rightarrow$ Create Version on Accept. |
| `/inbox` | `GET` | Retrieve all pending LLM responses. |
| `/inbox/:id/action` | `PATCH` | `Accept`/`Reject`/`Refine`. Trigger Code Sync on Accept. |
| `/webhooks/ci` | `POST` | Receive CI failure logs to generate Feedback Canvases. |
| `/sync/code` | `POST` | Manually trigger a push of accepted changes to VCS. |

### 4.2 Frontend Canvas Engine
The frontend uses a **Layered Canvas Stack**:
- **Layer 0 (Background):** Previous version raster image (Read-only).
- **Layer 1 (Active):** Apple Pencil input (Read/Write).
- **Layer 2 (Context):** CI-generated error highlights and LLM annotations.

---

## 5. Roadmap

### Phase 1: Foundation
- Implement PostgreSQL schema for Projects $\rightarrow$ Notebooks $\rightarrow$ Canvases $\rightarrow$ Versions.
- Build basic CRUD API for organizational hierarchy and version snapshots.
- Implement version retention logic (reaper task) based on $N$ versions.

### Phase 2: Async Flow & Inbox
- Implement job queue for LLM requests.
- Build Inbox UI with `Accept/Reject/Refine` workflow.

### Phase 3: Iterative Rasterization
- Implement canvas snapshotting and background layer loading.
- Update LLM logic to support multi-image (Previous + Current) context.

### Phase 4: The Developer Loop (Code & CI)
- **VCS Integration:** Implement the Code Synchronization Engine (Git API).
- **CI Gateway:** Implement the `/webhooks/ci` endpoint and automated Feedback Canvas generation.
- **RAG:** Integrate source code indexing for project-aware transcriptions.
