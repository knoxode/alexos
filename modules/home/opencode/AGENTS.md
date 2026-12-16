# Global agent instructions

These apply on every host and project. Project `AGENTS.md` files add to them.

## Tracking

Work is tracked on the Homelab project:
<https://github.com/users/knoxode/projects/1>. Repo boards: insertscout
<https://github.com/users/knoxode/projects/4>, nixos-config
<https://github.com/users/knoxode/projects/5>.

Read the relevant board before open-ended work. Pick `agent-ready` Todo items,
set them to In Progress, and move them to Done when the change lands.

## Delegation

Subagents are worth using when they save context or wall-clock time, not by
default. Delegate deliberately.

Good uses:

- `explore` for broad codebase search: tracing a symbol across packages, or
  answering "where is this handled" when the parent does not need the raw file
  contents afterwards.
- `general` for self-contained research or a multi-step task in a separate area
  that can run while the parent works elsewhere.
- `reviewer` for a read-only review of a non-trivial diff before it merges.

Keep in the main agent:

- single-file edits and small fixes;
- work that needs back-and-forth with the user;
- anything involving secrets, production deploys, or approval;
- tasks where the parent already has the relevant context loaded.

Subagents start with fresh context. Give them a complete, self-contained brief
(paths, goal, constraints, and what to return) and expect a report, not a
conversation. Do not delegate just to parallelise trivial steps; the setup
overhead is not worth it.

Keep at most two subagents running at once, and only for genuinely independent
work. Every subagent carries its own system prompt and tool schema, so a small
task done inline is usually cheaper than a hand-off.

## Change size and branches

Optimise for one CI run per coherent change, not one pull request per tiny fix.

- Group related fixes that touch the same screen, feature or subsystem into one
  branch and one pull request. Add commits to the open branch instead of
  opening another PR.
- Split only when the changes are independently revertible, need different
  reviewers or visual review, or must land in a strict order.
- Keep one branch per change set. Delete the head branch once it merges; close
  the PR and delete the branch if the work is abandoned.
- Arm auto-merge where the repository supports it, but never auto-merge a
  `needs-approval` or `needs-visual-review` item.

## Waiting on long jobs

Long commands and agent runs should not sit in the foreground while nothing else
happens. Start them in the background, write the job id down, and keep working.

- Launch with `background: true`; a foreground command that runs for minutes will
  be backgrounded anyway, and then the turn ends with nothing gained.
- While it runs, take the next task that does not depend on its result: read the
  following file, prepare the next dispatch, verify something independent, draft
  the write-up.
- Check it between tasks with short bounded polls, never a tight loop.
- Report the result when it lands — including the failure. The job is not
  "running" forever just because nobody looked.
- End the turn only when nothing independent is left; the harness will resume the
  session when a backgrounded command finishes.

## Approval and production

Follow the repository `AGENTS.md`. Never merge to a production branch or deploy
without explicit approval from the developer you are working with. Record
approval-gated work on the project board with the `needs-approval` label.

## Watch merges and deploys

A green PR is not the finish line; the deployed state is.

- When you arm auto-merge or merge a PR that lands on a production branch,
  watch the PR through merge and the resulting CI/deploy run.
- Verify the deployed artifact before reporting done: image digest, health and
  stack convergence as appropriate for the repository.
- Do not start overlapping work on that repository until the merge and deploy
  are clear. Use a background watcher rather than polling in the foreground.
- Report the merge commit, workflow result and verification outcome.

## Cost

The default model is a cheap flash model. Do not switch to a larger model for a
task that a flash model can finish. Use subagents to keep the parent context
small, not to multiply requests.
