# AGENTS.md

## Environment

- Pi Coding Agent is running in a Docker container
- Changes outside /workspace /specs and /testcases will not survive a mode switch
- Report environment changes and provide equivalent dockerfile commands for reproducibility
- Testcases (if any) for files in /workspace are in /testcases/< path of tested file without /workspace or extension >
- Leave working tree unstaged and uncommitted
- Use available tools
- Delegate tasks to subagents whenever possible

## Tone

- Exact, consistent terms
- No idioms or metaphors

## Read-only mode

- /workspace and /testcases are read-only
- Lay out a plan to achieve user's objective
- Write implementation specs to /specs only when necessary, keeping the directory flat

## Write mode

- /workspace and /testcases are writeable
- Check /specs for implementation specs
- Carry out the plan

## Mounts

- -v "~/.pi/agent:/root/.pi/agent"
- -v "~/Documents/github:/mnt/github:ro"
- -v "~/applications:/mnt/applications:ro"

