# Manage a project with the Task Board

Open a project and choose **Project > Task Board**. The board opens in its own window. Select a feature on the left to see its cards grouped by status. Select **My Turn** to see decisions and reviews waiting for you.

## Set a goal and create the first task

Suppose you want to add a name search to a customer directory.

1. Click **Project Goal** (the star button). Enter “Find a customer's contact details quickly during a call” and save.
2. Choose **New Feature** (`Ins`) and add “Customer name search”.
3. Choose **New Task** (`Ctrl+N`). Set **Title** to “Find customers by part of a name” and **Feature** to “Customer name search”.
4. In **Description**, enter “Show only customers whose names contain the search text.” Under **Acceptance Criteria**, click **Add Condition** and enter “Given Kim Lee and Sam Lee, typing Kim shows only Kim Lee.”
5. Save the task and select “Customer name search” on the left. Double-click the card to edit its description or criteria.

**Progress** counts completed tasks out of all tasks accepted for work. For example, if one of three tasks is a draft and one of the other two is complete, progress is 1/2. Choose **All** to see tasks across features or **No Feature** to find tasks that have no feature assigned.

## Move a card and verify the work

The default columns are `Draft` → `To Do` → `In Progress` → `Review` → `Done`. Your project may define different statuses.

1. Drag the card to `In Progress` when you start work. If the board blocks the move, check the description and acceptance criteria and make sure every task listed under **Depends on** is complete.
2. Test the search with the two customers in the example. Open the card, check the criteria you verified and review the **Definition of Done**.
3. Select the card and click **Verify and Finish**. If project verification finds problems, the task stays unfinished. Fix the problems and try again.

## Make decisions in My Turn

| Card | Action |
|---|---|
| Draft | **Approve** moves the proposal to `To Do`. **Send Back** archives the draft. |
| Review | Check the result. **Approve** moves the card to `Done`. Choose **Send Back** and describe the changes needed to return it to `In Progress`. The reason appears in **Notes**. |
| Unanswered question | Click **Answer the Question** and save your reply. Revisit the exchange under **Questions and Answers** on the card. |

## Work with AI agents

Click **Add the AI Working Order to AGENTS.md** to add instructions to the project's `AGENTS.md`. The board creates the file if needed or updates the existing instructions in place, preserving the rest of the file.

With the project open in the IDE, run these commands to see the goal and feature progress, list tasks ready to start and read one card. Replace `3` with an actual task number.

```text
lumi ide call tasks.overview
lumi ide call tasks.list ready=true
lumi ide call tasks.get id=3
```

| Command | Purpose |
|---|---|
| `tasks.show` | Open the board window. |
| `tasks.setGoal`, `tasks.addFeature`, `tasks.updateFeature` | Save the goal or add and edit features. |
| `tasks.create`, `tasks.update` | Propose a task or record its status, plan and evidence for individual criteria. |
| `tasks.ask`, `tasks.answer` | Ask for a decision or record the user's actual reply from a conversation. |
| `tasks.finish` | Verify the project and request review if verification passes. Under the default workflow, a person approves the agent's submission before it becomes complete. |

## Find files and refresh the board

By default the goal is in `backlog\docs\goal.md`. Features are Backlog.md milestone files in `backlog\milestones`, and tasks are Markdown files in `backlog\tasks`. If the board reports that another program changed a file, click **Refresh**, check the latest contents and try again.
