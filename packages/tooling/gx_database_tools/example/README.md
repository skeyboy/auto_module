# Verify an incremental schema in a disposable GX project

Use a new project with `gx` on PATH and a system SQLite library. Run from the project root, not from the database package:

```sh
gx add database
gx db add table notes --module journal --column body:text
gx db add dao notes --module journal
gx db migrate create create_notes
gx db add column notes score:int
gx db diff
gx db migrate create add_score
gx db verify
```

The generated database starts at v1; the final schema is v3. Existing rows receive a null score. Verification uses local test databases, not your device database.
