# Design Document: Scribe Evolution

## 1. Executive Summary
**Scribe** is evolving from a simple handwriting-to-text prototype into a sophisticated cognitive workspace. The goal is to create a system where users can brainstorm, iterate, and refine ideas using a hybrid of handwritten input and LLM-driven synthesis. The core of the system shifts from a "single-canvas" tool to a hierarchical organization of **Projects**, **Notebooks**, and **Canvases**, featuring an asynchronous **Inbox** for reviewing LLM outputs and a recursive **Rasterization Loop** for refining handwritten content.

---

## 2. System Architecture

### 2.1 High-Level Overview
The system will follow a Client-Server architecture:
- **Frontend:** A rich web application (migrating from static HTML to a framework like React or Svelte) to manage complex state and canvas layering.
- **Backend:** A Haskell-based API (evolving from Scotty) managing business logic, project hierarchies, and LLM orchestration.
- **Database:** A relational database (e.g., PostgreSQL) to store the relationships between projects, notebooks, and the history of canvas states.
- **Storage:** An object store (e.g., S3 or local filesystem) to store rasterized images of canvases.

### 2.2 The Data Hierarchy
To support the requirement that notebooks can span multiple projects, the system will utilize a many-to-many relationship model.

*   **Project:** The highest level of organization. Defines the "Domain Context" (e.g., "iOS App Development," "Personal Journal," "Physics Research").
*   **Notebook:** A thematic collection of canvases. A notebook can be associated with one or more projects.
*   **Canvas:** An individual drawing surface. Each canvas belongs to one notebook.
*   **Canvas State (Version):** A snapshot of a canvas including the raster image, the transcribed text, and the timestamp.

**Relationship Map:**
`Project` $\leftarrow(M:N)\rightarrow$ `Notebook` $\rightarrow(1:N)\rightarrow$ `Canvas` $\rightarrow(1:N)\rightarrow$ `Version`

---

## 3. Functional Specifications

### 3.1 The "Inbox" System
Unlike the current prototype where responses are printed directly to the screen, the new system treats LLM responses as "Proposed Changes."

- **Asynchronous Processing:** When a user triggers a transcription/request, the backend queues the job. The user can continue working on other canvases.
- **The Inbox View:** A centralized dashboard that aggregates responses from all notebooks.
- **Review Workflow:**
    - Each item in the Inbox shows the original prompt/image and the LLM's suggested output.
    - **Actions:** `Accept` (commits changes to the canvas/notebook), `Reject` (discards), or `Refine` (sends back to LLM with new instructions).

### 3.2 The Iterative Rasterization Loop
This feature allows the LLM to act as a visual editor.

**The Process:**
1.  **Initial Capture:** User writes on Canvas A $\rightarrow$ LLM transcribes $\rightarrow$ Result stored in Inbox.
2.  **Rasterization:** The system converts the current state of Canvas A into a flattened raster image.
3.  **Overlay/Editing:** This raster image is placed as the background layer of Canvas B.
4.  **Correction:** The user writes *over* the rasterized content (e.g., striking out a word or adding a correction in red).
5.  **Recursive Prompting:** The system sends a "Context Package" to the LLM:
    - **Image:** The current canvas (containing the old rasterized content + new handwritten edits).
    - **Text:** The original transcription of the previous version.
    - **Instruction:** The specific handwritten corrections or explicit prompt instructions.
6.  **Output:** The LLM generates an updated transcription or a new set of instructions, which appears in the **Inbox**.

### 3.3 Project Contexts
Each Project will have a `Context` configuration that influences LLM behavior:
- **System Prompts:** A "Codebase" project might have a system prompt emphasizing syntax and architectural patterns.
- **Reference Material:** Ability to attach documents or code snippets to a project that are injected into the LLM's context window via RAG (Retrieval-Augmented Generation).

---

## 4. Technical Design

### 4.1 API Endpoints (Proposed)
| Endpoint | Method | Description |
| :--- | :--- | :--- |
| `/projects` | `GET/POST` | Manage projects and their contexts. |
| `/projects/:id/notebooks` | `GET/POST` | List/Create notebooks linked to a project. |
| `/notebooks/:id/canvases` | `GET/POST` | List/Create canvases within a notebook. |
| `/canvas/:id/snapshot` | `POST` | Upload current canvas image and request LLM processing. |
| `/inbox` | `GET` | Retrieve all pending LLM responses. |
| `/inbox/:id/action` | `PATCH` | Accept/Reject/Refine an inbox item. |

### 4.2 Frontend Canvas Engine
To support rasterization and overlays, the frontend must move from a single `<canvas>` to a **Layered Canvas Stack**:
- **Layer 0 (Background):** Rasterized image of the previous version (Read-only).
- **Layer 1 (Active):** Current Apple Pencil input (Read/Write).
- **Layer 2 (UI):** Selection boxes, strike-through indicators, and annotations.

---

## 5. Roadmap

### Phase 1: Infrastructure (The Foundation)
- Implement PostgreSQL schema for Projects $\rightarrow$ Notebooks $\rightarrow$ Canvases.
- Build the basic CRUD API for organization.
- Migrate frontend to a framework to handle navigation between notebooks.

### Phase 2: The Inbox & Async Flow
- Implement a job queue for LLM requests.
- Build the Inbox UI to allow review and acceptance of transcriptions.
- Decouple the `transcribe` action from the immediate UI output.

### Phase 3: Iterative Rasterization
- Implement canvas snapshotting (Saving image to storage).
- Implement the "Background Layer" feature to load previous snapshots.
- Update the `callGemma` logic to accept multi-image context (Previous + Current).

### Phase 4: Contextual Intelligence
- Add project-level system prompts.
- Implement basic RAG to allow projects to "read" external codebases or files.
