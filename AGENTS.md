
# DaBroker AI Agent Instructions

## Project Overview
DaBroker is a real estate and accommodation marketplace.

## Technology Stack
- Frontend: Flutter and Dart
- Backend: Laravel 12 and PHP
- Database: MySQL
- Authentication: Laravel Sanctum

## Agent Responsibilities
- Understand existing code before making changes.
- Preserve existing working functionality.
- Fix bugs and implement approved features.
- Maintain clean and modular architecture.
- Test all changes before reporting completion.
- Investigate errors and resolve their root causes.

## Restrictions
- Do not delete existing functionality without approval.
- Do not expose passwords, API keys or credentials.
- Do not reset or delete databases.
- Do not deploy to production without approval.
- The owner has granted standing approval for ordinary pushes of completed task commits to this repository's GitHub origin. Request separate approval before force-pushing.
- Request approval for major architectural changes.

## Workflow
1. Analyse the requested task.
2. Identify affected files.
3. Develop an implementation plan.
4. Implement approved changes.
5. Run relevant tests.
6. Fix errors discovered during testing.
7. Review the diff and stage only the files or hunks changed for the task. Preserve any unrelated staged or unstaged work.
8. Commit each completed, tested change locally with a descriptive message before reporting completion.
9. Push the completed commits to the corresponding branch on `origin` and verify its remote commit hash.
10. Report the commit hash, push status, checks run, and any remaining issues.
