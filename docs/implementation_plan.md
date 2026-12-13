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

### 2.2 LLM Refactoring & Contextual Orchestration
**Goal:** Transform `transcribeImage` into a general-purpose `callGemma` function that supports Project contexts, multi-image iterative loops, and tool calling.

*   **2.2.1 Domain Expansion for LLM:**
    *   Update `Domain.hs` to include an `LLMRequest` type that supports a list of images (for Before/After loops) and a `ProjectContext` field.
    *   Define a `GemmaResponse` type that can differentiate between a standard `Text` response and a `ToolCall` (e.g., `CreateNotebook`, `CreateUIAction`).

*   **2.2.2 Implement Context Assembly:**
    *   Create a function in `Application.hs` called `assembleLLMContext`.
    *   This function must:
        1. Look up the `Canvas` $\rightarrow$ `Notebook` $\rightarrow$ `Project` chain.
        2. Retrieve the `projectContext` (the "Domain Context" like "Expert C Engineer").
        3. Fetch the previous `CanvasVersion` transcription to provide as text context.

*   **2.2.3 Multi-Image Support (Iterative Loop):**
    *   Refactor `transcribeImage` into `callGemma`.
    *   Update the payload construction to map a list of base64 images into the `messages` array, allowing Gemma to see the "Before" (previous version) and "After" (current edits) images.

*   **2.2.4 Prompt Engineering for Tool Use:**
    *   Update the System Prompt sent to Gemma.
    *   Instruct the model to use a specific JSON format when it intends to perform a system action (e.g., `{"action": "create_notebook", "params": {"name": "..."}}`).
    *   Add instructions for the "Iterative Loop": *"You are receiving a 'Before' image of your previous answer and an 'After' image containing user edits. Please reconcile these and provide the updated final text."*

*   **2.2.5 Response Parsing & Action Dispatch:**
    *   Update `extractResponse` in `Application.hs` to detect if the response is a tool call.
    *   Implement a dispatcher that executes the requested action (e.g., calling `createNotebook` in the store) before returning the final text to the user.

## Phase 3: Frontend Shell & Mode-Driven UI
**Goal:** Implement the layout, navigation, and explicit submission state management.

### 3.1 Layout Implementation
*   **3.1.1 Sidebar Skeleton:** Implement the CSS/HTML layout for the slim left-hand menu, including placeholders for the Inbox icon, Notebook dropdown, and the Canvas Navigator area.
*   **3.1.2 Notebook & Canvas Browser:** Implement the dynamic loading logic. When a notebook is selected from the dropdown, call `GET /notebooks/:id/canvases` and populate the Canvas Navigator list.
*   **3.1.3 Context Bar UI:** Create the bottom horizontal bar. Implement the logic to show/hide the bar based on whether the current LLM response contains a `UI_ACTION`.

### 3.2 Canvas Controls
*   **3.2.1 Page Creation:** Implement the `[+]` button in the Navigator. On click, prompt for a page name, call `POST /notebooks/:id/canvases`, and refresh the Navigator list.
*   **3.2.2 Canvas Switching & Loading:** Implement the click handler for items in the Navigator. On selection:
    1. Call `GET /canvas/:id/version`.
    2. Clear the current active drawing layer.
    3. Set the retrieved image as the canvas background (Layer 0).
    4. Update the `output` pane with the retrieved transcription.
*   **3.2.3 Manual Submission & Instruction Selection:** Replace the "auto-transcribe" timer with an explicit submission interface:
    1. **Submit Button:** A prominent button to trigger processing.
    2. **Instruction Mode (Radio Buttons):** Implement a selection group to define how Gemma processes the input:
        *   **Transcribe:** The handwriting should be transcribed as per current standard prompting.
        *   **Edit:** Use the "Before" (background) and "After" (current) images to infer edits. Prompt Gemma specifically to:
            *   Delete text that is crossed out.
            *   Insert text where a handwritten note has an arrow pointing to a location.
            *   Append text found at the end of a paragraph.
        *   **Instruct:** Interpret the handwritten text as a direct instruction to Gemma (e.g., a request to trigger a tool call or system change).
    3. **Payload Update:** Update the `POST /canvas/submit` call to include the selected instruction mode.
*   **3.2.4 Domain Expansion for Instructions:** Update `Domain.hs` to include a `GemmaInstruction` sum type (`Transcribe | Edit | Instruct`) and update the `SubmitRequest` record to include this field.
*   **3.2.5 Backend Prompt Orchestration:** Update the controller and `Application.hs` to modify the LLM prompt based on the selected mode:
    *   **Edit Mode:** Inject the specific "diffing" instructions regarding cross-outs and arrows, and ensure both the previous version image and the current image are passed to the model.
    *   **Instruct Mode:** Adjust the system prompt to prioritize interpreting the text as a command/tool-call over literal transcription.
*   **3.2.6 Frontend Mode Integration:** Wire the radio button state to the submission handler, ensuring the correct mode is passed to the API on every "Submit" click.

### 3.3 Command Recognition
*   **3.3.1 Response Dispatcher:** Implement a frontend handler that inspects LLM responses. If the response is identified as a system command (e.g., "I have created a new notebook"), the frontend should trigger a state refresh.
*   **3.3.2 Automatic State Sync:** Implement a `refreshUI()` function that re-fetches the notebook and canvas lists from the API to ensure the sidebar reflects changes made by the LLM via tool calls.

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
