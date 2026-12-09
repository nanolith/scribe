# UI Design: Scribe Prototype

## 1. General Layout
- **Navigation (Left-Hand Menu):** A slim, vertical sidebar.
    - **Inbox Icon:** Quick access to pending LLM responses.
    - **Notebook Selector:** A dropdown list of existing notebooks.
    - **Canvas Navigator:** A nested list (appearing under the selected notebook) showing all pages in the current notebook.
- **Main Workspace (Center):** The active "Pad" (Canvas).
- **Context Bar (Bottom):** A dynamic horizontal bar that appears only when the LLM suggests actions or requires user confirmation.

## 2. Interaction Model
- **Mode-Driven Input:**
    - Users can write naturally on the pad.
    - **Commands:** Users can write specific text commands (e.g., *"Create a new notebook named 'Project Alpha'"*). The LLM interprets these as intent to modify the application state.
- **Explicit Submission:**
    - There is no "auto-transcribe" for final submissions.
    - A prominent **"Submit"** button must be clicked to send the current canvas state to the LLM. This allows for deliberate composition.
- **Actionable Feedback:**
    - When the LLM returns a result that requires a system change (e.g., "I've created a task list for you"), the **Context Bar** at the bottom populates with buttons (e.g., `[Create Task List]`, `[Ignore]`).

## 3. Selection & Navigation
- **Switching Pages:** Clicking a canvas name in the **Canvas Navigator** switches the active workspace. The current canvas is saved, and the selected canvas's state is loaded.
- **Adding Pages:** A `[+]` button located at the top of the Canvas Navigator allows the user to instantly create a new blank page in the active notebook.
- **Visual Cue:** The active canvas in the navigator is highlighted (e.g., a subtle background color change) to provide orientation.

## 4. The Iterative Editing Loop
- **Rasterization:** When the LLM provides an "Answer," that content is rasterized directly onto the pad.
- **Visual Correction:**
    - The user can draw over the rasterized answer.
    - **Cross-outs:** Striking through text indicates deletion.
    - **Margin Notes:** Writing in the margins indicates additions or modifications.
- **Recursive Prompting:**
    - When the user hits "Submit" on a corrected pad, the system sends both the **"Before" image** (the original LLM answer) and the **"After" image** (the user's edits) to the LLM to synthesize the final version.

## 5. LLM Tool Integration
- **Notebook Queries:** The LLM is provided with tools to `list_notebooks` or `get_notebook_content`.
- **UI Action Items:** The LLM can trigger `create_ui_action(label, payload)`, which populates the bottom Context Bar.
