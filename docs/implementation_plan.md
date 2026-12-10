# Implementation Plan: Scribe Prototype

This plan is designed for an LLM (Gemma 4 31B) to follow. It breaks the implementation into logical phases, moving from the backend abstraction to the frontend interaction.

## Phase 1: Domain Modeling & Storage Abstraction
**Goal:** Establish a database-agnostic layer bound in a monad stack with version retention.

1.  **Define Domain Types:** Create a `Domain.hs` file.
    - Define `Project`, `Notebook`, `Canvas`, and `CanvasVersion`.
    - Ensure `VersionId` is a monotonically incrementing `Int`.
    - Define `ScribeConfig` to hold the `maxCanvasVersions` (N) value.
2.  **Create the Store Interface:** Define a typeclass `MonadScribeStore m` that includes:
    - **Config:** `loadConfig`, `saveConfig`.
    - **Hierarchy:** `loadNotebooks`, `saveNotebook`, `loadCanvases`, `saveCanvas`.
    - **Content:** `saveVersion`, `loadLatestVersion`, `loadVersions`, `deleteOldestVersion`.
3.  **Implement In-Memory Store:** Create an `InMemoryStore.hs` using `TVar`.
    - Implement the storage of versions as a `Map CanvasId [CanvasVersion]`.
    - **Retention Logic:** In `saveVersion`, check if the number of versions for the canvas exceeds `maxCanvasVersions`. If so, delete the version with the lowest `VersionId`.
4.  **Define the App Stack:** Implement a monad stack (e.g., `newtype AppM a = AppM { runAppM :: ReaderT AppConfig IO a }`).

## Phase 2: Backend API Expansion
**Goal:** Transition from a single `/transcribe` endpoint to a structured API.

### 2.1 Route Implementation
Each subtask requires implementing the Scotty route in `Main.hs` and wiring it to the appropriate `MonadScribeStore` function via `AppM`.

*   **2.1.1 `GET /config`**: Retrieve the current `ScribeConfig`.
*   **2.1.2 `PATCH /config`**: Update `ScribeConfig` (e.g., changing the version retention limit $N$).
*   **2.1.3 `GET /notebooks`**: List all available notebooks.
*   **2.1.4 `POST /notebooks`**: Create a new notebook.
*   **2.1.5 `GET /notebooks/:id/canvases`**: List all canvas pages belonging to a specific notebook.
*   **2.1.6 `POST /notebooks/:id/canvases`**: Create a new blank canvas page (metadata only) within a notebook.
*   **2.1.7 `GET /canvas/:id/version`**: Retrieve the latest `CanvasVersion` (image + transcription) for a specific canvas.
*   **2.1.8 `POST /canvas/:id/version`**: Manually save a new snapshot (image + transcription) to the version history.
*   **2.1.9 `POST /canvas/submit`**: Orchestrate the "Submit" workflow:
    1. Receive image data.
    2. Save current state as a `CanvasVersion`.
    3. Trigger LLM call.
    4. Create an Inbox entry with the result.

### 2.2 LLM Refactoring
*   **Refactor `callGemma`**: Modify the LLM call to accept a "context" object (including the current notebook name, project context, and any "Before" images for the iterative loop).

## Phase 3: Frontend Shell & Mode-Driven UI
**Goal:** Implement the layout and basic state management.

1.  **Layout Implementation:**
    - Create the slim left-hand menu (Inbox + Notebook Dropdown).
    - Implement the **Canvas Navigator** (nested list under the notebook selector).
    - Implement the bottom Context Bar (hidden by default).
2.  **Canvas Controls:**
    - Implement the `[+] New Page` button in the Navigator $\rightarrow$ `POST /notebooks/:id/canvases`.
    - Implement the "Submit" button $\rightarrow$ `POST /canvas/:id/version` (Save current) $\rightarrow$ `POST /canvas/submit` (Process).
    - Add logic to switch active canvases by calling `GET /canvas/:id/version` and updating the drawing surface.
3.  **Command Recognition:**
    - Implement logic to handle LLM responses that are identified as "Commands" (e.g., if the LLM returns a JSON payload indicating a notebook or canvas should be created).

## Phase 4: LLM Tooling & Context Bar
**Goal:** Enable the LLM to interact with the UI and the data store.

1.  **Implement Tool Definitions:** Define the JSON schema for tools: `list_notebooks`, `create_notebook`, `list_canvases`, and `create_ui_action`.
2.  **Tool Execution Loop:**
    - Modify the backend to parse tool calls from Gemma 4.
    - If `create_ui_action` is called, the API response should include an `actions` array.
3.  **Frontend Action Rendering:**
    - When the frontend receives an `actions` array, render the corresponding buttons in the bottom Context Bar.

## Phase 5: Iterative Rasterization Loop
**Goal:** Implement the "Before/After" visual editing flow.

1.  **Rasterization Logic:**
    - When the LLM returns an answer and user accepts, the frontend renders this as a background image (Layer 0) on the canvas.
2.  **Overlay Layer:**
    - Allow the user to draw on a transparent layer (Layer 1) over the rasterized answer.
3.  **Multi-Image Submission:**
    - Update the `Submit` function to send two images: the original rasterized answer (Before) and the current canvas state including edits (After).
4.  **Prompt Engineering:**
    - Update the system prompt to instruct Gemma 4: *"You are receiving a 'Before' image of your previous answer and an 'After' image containing user edits (cross-outs and margin notes). Please provide the updated final text."*
