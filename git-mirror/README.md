# Git Mirror

`git-mirror.sh` clones a Git repository with `git clone --mirror` and turns the result into an ordinary working copy, so that every branch of the remote exists as a local branch with its full history, instead of only the default branch that a normal clone checks out. A mirror copies every ref on the remote, which can include hosting-specific refs such as GitHub's pull-request refs, so the clone may be much larger than a normal one.

## Requirements

The script needs bash and Git.

## Usage

The script takes exactly two arguments, the URL of the repository and the folder to create.

```bash
./git-mirror.sh <repo-url> <destination>
./git-mirror.sh https://github.com/username/repo.git /path/to/destination
```

With any other number of arguments it prints a usage line and exits with status 1. The destination should be a folder that does not exist yet or is empty, for the reasons given under Notes.

## How it works

The script first runs `git clone --mirror <repo-url> <destination>`, which creates a bare repository directly in the destination folder, then changes into that folder and sets `core.bare` to `false`. It creates a `.git` subfolder, moves everything else in the destination into it, and checks out the branch that `HEAD` points to, which is whatever the remote's `HEAD` pointed to at clone time. A final `git reset --hard` fills the working tree and the index from that commit, after which the script prints a success message.

The result is a working copy in which every branch is a local branch under `refs/heads/`, so `git branch` lists them all and there are no remote-tracking branches under `origin/`.

## Notes

The mirror configuration stays in place after the conversion, with `remote.origin.mirror` set to `true` and the fetch refspec set to `+refs/*:refs/*`. That has two consequences. A plain `git push` becomes a mirror push, which pushes every local ref and deletes every ref on the remote that does not exist locally. A `git fetch` force-overwrites local branches with the remote's state, discarding local commits on them, and while a branch is checked out Git refuses to fetch into it and the whole fetch fails with `refusing to fetch into branch ... checked out`.

To use the copy as a normal clone instead, one option is to switch the remote to the standard configuration.

```bash
git config --unset remote.origin.mirror
git config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
git config --unset remote.origin.tagopt          # recent Git sets --no-tags on mirrors
git fetch
git branch --set-upstream-to=origin/main main   # repeat for each branch you push
```

The script does not check whether the clone succeeded and does not stop on errors, so the destination should always be a new or empty folder. If the destination is already a Git repository, the clone fails but the script still runs `git checkout` and `git reset --hard` in it, discarding any uncommitted work there. If it is a non-empty folder that is not a repository, the clone fails as well and the script moves the folder's contents into a new `.git` subfolder. Unless the destination folder is missing after a failed clone, in which case the script exits, the success message is printed regardless of what happened before it.

## License

BSD 2-Clause, see [LICENSE](./LICENSE).
