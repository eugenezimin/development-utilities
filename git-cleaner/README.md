# Git Cleaner

`git-cleaner.sh` deletes one file from the entire history of a Git repository with [BFG Repo-Cleaner](https://rtyley.github.io/bfg-repo-cleaner/). It is meant for the case where a secret, such as a `.env` file with passwords or API keys, was committed at some point and has to disappear from every commit, not only from the latest one.

## Requirements

The script needs bash, `tput`, Git, and Java 11 or later, because the bundled `bfg-1.15.0.jar` is compiled for Java 11. [sbt](https://www.scala-sbt.org/) is needed only for the fallback build described below.

## Installation

No installation is needed, since this folder already contains `bfg-1.15.0.jar` and that bundled jar is the supported way to run the script.

The script looks for a file matching `bfg*.jar` in the current working directory, which is why it has to be started from inside the `git-cleaner` folder. If it finds no jar there, it tries to build one by running `sbt "bfg/assembly"` in `./bfg-repo-cleaner` and copies the result next to the script. That folder is a Git submodule pointer, and because the repository has no `.gitmodules` file, a fresh clone leaves it empty, so the fallback works only after the BFG sources have been placed there by hand.

## Usage

Before running the script, delete the file in the repository and commit that deletion. BFG protects the current `HEAD` commit by default and never rewrites it, so if the file is still present there, its latest copy survives the cleanup.

```bash
cd git-cleaner
./git-cleaner.sh
```

The script then asks for the repository path and the file name, and asks for confirmation before changing anything.

```plaintext
######################################################
#              Git Repo History Cleaner              #
######################################################

Enter path to repo to clean (absolute): /path/to/your/repo
Enter the filename to delete (from repo's root): .env
The following file will be deleted: .env

Do you want to continue? (y/n): y
Deleting...
<BFG output>
Cleaning up repository (expiring reflog and running gc)...
<git gc output>
Done. '.env' has been removed from the history of '/path/to/your/repo'.
Remember to force-push the cleaned branches/tags to any remotes: git push --force
```

Use an absolute path for the repository, because `~` is not expanded and a relative path is resolved against the `git-cleaner` folder. Only a lowercase `y` starts the cleanup and only a lowercase `n` exits, while any other key is ignored.

After the script finishes, push the rewritten history to every remote with a force push, and make sure that anyone else with a clone fetches the new history instead of pushing the old one back.

## How it works

The script checks that the repository folder exists and that it contains a `.git` directory, so worktrees and submodules, where `.git` is a file, and bare repositories are rejected. It then runs `java -jar bfg-1.15.0.jar --delete-files <name> <repo>` and treats the run as failed when BFG exits with an error or prints an error message, because BFG sometimes exits with status 0 even when it rejects its arguments. After a successful run it removes the old objects with the following command.

```bash
git reflog expire --expire=now --all && git gc --prune=now --aggressive
```

## Notes

BFG matches files by name only, so the script passes just the base name of whatever was entered, and every file with that name in any folder is deleted from history. Entering `config/.env` therefore deletes `.env` everywhere, and the script prints a warning when the input contains a path.

Removing a secret from history does not make it secret again, because anyone who cloned or fetched the repository earlier still has it, so the leaked credentials should be rotated as well.

## License

MIT, see [LICENSE](./LICENSE). The bundled `bfg-1.15.0.jar` and the `bfg-repo-cleaner` sources are a separate third-party project by Roberto Tyley, licensed under GPLv3.
