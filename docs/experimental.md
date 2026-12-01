# Experimental features

> **Experimental.** These features are off by default. They can change, break, or go away in
> any release. Turn one on in the menu (**Experimental**).

<p align="center">
  <img src="../assets/experimental-menu.png" width="420" alt="Gear menu with the Experimental submenu open: the notice 'Experimental: can change or break' and the checked items 'Answer Questions in the Notch' and 'Answer Permissions in the Notch'">
</p>

- **Answer Questions in the Notch.** When a session ends its turn with a question, the
  expanded notch shows a card below the session row: the recap that the assistant wrote, the
  question, and its options. Pick an option, then click **Send**. The session continues with
  your answer. A long recap opens on its last lines: scroll up to read the rest. Headings,
  lists, tables and code blocks show as they do in Jean.

  <p align="center">
    <img src="../assets/question-text.png" width="400" alt="Card for a question asked as text: the recap 'The login redirect is fixed on fix/login-redirect. 42/42 tests pass.', the question 'How do you want to ship the fix?' and three options"><br>
    <em>A question asked as text ("Reply with a number:"), with the recap above it.</em>
  </p>
  <p align="center">
    <img src="../assets/question-tool.png" width="400" alt="Card for a Claude AskUserQuestion call: a single-select question about the test framework with radio buttons, and a multi-select question about CI checks with check boxes, each option with a description"><br>
    <em>A Claude <code>AskUserQuestion</code> call: radio buttons for one answer, check boxes for several.</em>
  </p>
  <p align="center">
    <img src="../assets/question-picked.png" width="400" alt="The same card with Vitest, Lint, Type check and Unit tests picked, and the orange Send button enabled"><br>
    <em>Options picked: <strong>Send</strong> turns orange when every question has an answer.</em>
  </p>

  - JeanNotch finds the same questions that Jean shows as buttons: a reply cue ("Reply with a
    number:", "Reply with one option.", "Reply with one or more numbers:", "Reply with any
    options.") next to a numbered list of 2 to 8 options, in the last message of the session.
    Jean's prompt asks every agent for this form. One message can ask several questions: the
    card shows them all. A cue with "one or more", "any", "numbers" or "options" gets check
    boxes; the others get radio buttons. A Claude `AskUserQuestion` tool call also gets a
    card, with check boxes for a question that takes several answers. Claude has that tool
    only in Supervised mode, or in Full access mode with Chrome on (Jean then gives Claude a
    permission tool, and the Claude CLI shows the question tool only with one).
  - The session row changes from "Done" to "Question". It stays in the list until the next run
    of the session starts, or until you turn the feature off.
  - The card needs two clicks (pick, then send), because the notch can open under your pointer.
    For an `AskUserQuestion` call, **Send** needs an answer to every question. For questions
    asked as text, one answer is enough, as in Jean: the others are sent as "No answer".
  - JeanNotch sends your answer as a chat message. For a question asked as text, the message is
    the same as the one that Jean's buttons send (for example "2. Blue", or each question
    followed by its picks when the message asks several). Jean starts the next
    run with the model and mode that the session has.
  - JeanNotch sends the same MCP servers as Jean's window: the session's list, else the
    project's, else your default list, plus servers that Jean has not seen before. It also
    sends Jean's Chrome switch. It reads these settings when you click **Send**, so a change
    in Jean applies at once.
  - For an `AskUserQuestion` card, JeanNotch also saves your answer in the session, as Jean's
    own card does, so Jean shows which options you picked. On the first message of a session,
    Jean's automatic naming can probably overwrite that saved answer. The answer is still sent.
  - The notch cannot take keyboard input. To type a different answer, click the session row
    and answer in Jean.
  - JeanNotch finds a question asked as text when a run ends. It does not find one that was
    asked before JeanNotch started. The alert for such a run is still the "done" sound and
    confetti.
  - An OpenCode 2.x `question` tool call gets the same card as an `AskUserQuestion` call,
    while the run waits for it. **Send** needs an answer to every question. JeanNotch sends
    the picked options to the open run (`answer_opencode_question`), as Jean's own card does,
    and the same run goes on: no new message. It then saves your answer in the session, so
    Jean shows which options you picked. The card goes away when the run goes on or ends,
    also when you answer in Jean. If Jean refuses the answer, the card stays with the error.
    An OpenCode question asked before JeanNotch started has no card. When the run ends, Jean
    saves the session as waiting on a question (it does so for every run with an OpenCode
    question, also an answered one), so the row shows "Question" again, without a card, until
    you open the session in Jean or mark it read.
  - Codex question tools have no card yet.
  - While this is on, JeanNotch reads the last run of each session that ends a run
    (`get_session`). When you click **Send**, it also reads the project and preference
    lists and the MCP servers (`list_projects`, `load_preferences`, `get_mcp_servers`), and
    for an `AskUserQuestion` card it saves the answer (`update_session_state`). For an
    OpenCode card it calls `answer_opencode_question`, then `get_session` and
    `update_session_state`.
    While it is off, JeanNotch sends no message or answer to a session.
  - `defaults write build.jean.notch experimental.answerQuestions -bool true` also turns it on
    (restart JeanNotch after).

- **Stop Sessions from the Notch.** Put the pointer on a running session row: a ■ button
  shows in place of the token count and time. Click it once: it changes to a red **Stop?**.
  Click **Stop?** to stop the run.
  - One click never stops a run, because the notch can open under your pointer. Move the
    pointer off the row and **Stop?** changes back to ■.
  - JeanNotch asks Jean to cancel the run (`cancel_chat_message`). The row then shows the
    state that Jean sends: a stopped run is idle, so the row leaves the list.
  - If Jean cannot stop the run, a short red error shows below the row, and the row stays.
  - While this is off, JeanNotch shows no stop button and stops nothing.
  - `defaults write build.jean.notch experimental.stopSessions -bool true` also turns it on.

- **Answer Permissions in the Notch.** When a Claude session in Supervised mode asks to use a
  tool, the session row shows "Approval" and a card shows below it: the tool name and its input
  (the command for `Bash`; 3 lines, then it scrolls). Click **Deny** to deny at once. Click
  **Allow**, then **Allow?**, to allow. The session then continues.

  - Only Claude in Supervised mode asks during a run. A tool that Claude denies by itself
    shows in Jean at the end of the run: that gets no card. Codex and OpenCode permission
    requests have no card yet.
  - There is no "always allow". To allow a tool for the next runs, open Jean.
  - The card goes away when you answer, when the run continues or ends, or when you answer
    in Jean's window. Jean sends no event for an answer in its window, so the card can stay
    until the run's next tool or the end of the run. If you then click, Jean refuses the
    answer: the card shows the error for a few seconds and goes away.
  - JeanNotch sees only the requests that come while it runs. After a restart of JeanNotch,
    answer an open request in Jean.
  - While this is on, JeanNotch answers with `respond_claude_permission`. While it is off,
    JeanNotch sends no answer.
  - `defaults write build.jean.notch experimental.answerPermissions -bool true` also turns it on
    (restart JeanNotch after).

- **Approve Plans in the Notch.** When a session waits for you to approve its plan, the row
  says "Plan" and the expanded notch shows the plan in a card below it. Scroll the plan, then
  click **Approve**. The session starts to implement the plan in build mode (auto-accept
  edits), as when you click **Approve** in Jean.

  - JeanNotch does what Jean's own **Approve** button does: Jean marks the plan approved, sets
    the session to build mode, and sends the same message ("Plan approved. Begin implementing
    the changes now…", or Jean's Codex message). Jean's build model, thinking and effort
    settings apply as in Jean. MCP servers and the Chrome switch are sent as for a question.
  - **Approve (Full access)** and plan edits stay in Jean: click the session row to open it.
  - The card shows the plan file (`~/.claude/plans/…`) when the session has one, else the plan
    in the last message. It goes away when the plan is approved, in the notch or in Jean, or
    when a new run starts.
  - One click approves. The card is below the session row, out of the way of the pointer when
    the notch opens.
  - While this is on, JeanNotch reads the last run of each session that waits on a plan
    (`get_session`, `read_plan_file`). When you click **Approve**, it calls
    `mark_plan_approved`, `update_session_state`, `broadcast_session_setting` and
    `send_chat_message`, after it reads the same settings as for a question.
  - `defaults write build.jean.notch experimental.approvePlans -bool true` also turns it on
    (restart JeanNotch after).
