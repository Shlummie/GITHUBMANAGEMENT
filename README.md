# Public repo staging scripts

Small Windows PowerShell and Bash scripts for turning a folder of private projects into
clean public repositories. You describe which projects to publish and which files from each
one to keep in a JSON manifest. The scripts then copy them into a separate staging folder,
add a license and security policy, and can rewrite the history of projects you publish
with their history.

The scripts never modify the source projects, never push, and never talk to GitHub.
Publishing the staged repositories is left to you.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7
- Git
- Bash (Git Bash, WSL, or Linux/macOS) for `Rewrite-History.sh`

## Workflow

1. Copy the example manifest and edit it:

   ```powershell
   Copy-Item publish.example.json publish.json
   ```

   ```json
   {
     "sourceRoot": "%USERPROFILE%\\projects",
     "repositories": [
       { "name": "example-cli", "source": "ExampleCli", "items": ["src", "tests", "README.md"] },
       { "name": "example-app", "source": "ExampleApp", "items": ["app", "Start_App.cmd"],
         "renames": { "Start_App.cmd": "Start_Example_App.cmd" } },
       { "name": "example-library", "source": "ExampleLibrary", "history": true }
     ]
   }
   ```

   - `sourceRoot`: folder the `source` entries are relative to. Environment variables are
     expanded. A relative value is resolved against the manifest's folder. If you leave it
     out, the manifest's folder is used.
   - `name`: name of the staged repository folder (letters, digits, `.`, `_`, `-`).
   - `items`: files and folders copied from the source. Only these are copied, so anything
     you don't list (`.env`, databases, logs, build output) is left behind.
   - `history: true`: clone the source repository with its full history instead of copying
     selected files. Use `Rewrite-History.sh` afterwards to strip files and rewrite author emails.
   - `renames`: optional moves inside the staged repository, applied after copying.

   `publish.json` and `repos/` are gitignored.

2. Stage the repositories:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Stage-PublicRepos.ps1
   ```

   The default output folder is `repos\`, next to `scripts\`. You can choose others with
   `-Manifest <path>` and `-RepoRoot <path>`. The script refuses to run if the output folder
   already exists, and it refuses any path outside it.

3. Add `LICENSE` (MIT) and `SECURITY.md` to every staged repository:

   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Apply-CommonFiles.ps1 -CopyrightHolder "Your Name"
   ```

   `-Year` defaults to the current year. The templates are in `templates/`. Existing
   `LICENSE` and `SECURITY.md` files are overwritten.

4. For repositories staged with history, remove a path from every commit and replace an
   author/committer email:

   ```bash
   scripts/Rewrite-History.sh repos/example-library secrets.json old@example.com "New Name" new@users.noreply.github.com
   ```

   This uses `git filter-branch` on all branches and tags, deletes the backup refs, and
   prunes unreachable objects. Run it only on the staged clone. It rewrites the index, so a
   removed file can still be in the working tree as an untracked file. Delete it before
   committing. Run the script once for each path. For large repositories or complex
   rewrites, [git-filter-repo](https://github.com/newren/git-filter-repo) is faster and
   more flexible.

5. Review every staged repository yourself before publishing. Search its files and its full
   history for names, emails, paths, keys, and other personal data. The scripts only copy
   what you list. They don't scan file contents.

## License

MIT. See [LICENSE](LICENSE).
