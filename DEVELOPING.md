# Developing the collection

Using the playbooks needs nothing installed beforehand: `bootstrap.sh` installs `ansible-core` and `git` with `apt` and does the rest (README, Running it). Changing the collection needs more: the tools its checks run, Docker for the checks in containers, and a few programs `util/update-pins.py` calls. The playbooks install none of these, since TextbookImprover doesn't need them, and its `developer` profile is for working on TextbookImprover, not on the collection.

The commands below are for Ubuntu 24.04 and 26.04 and Debian 13. [On Ubuntu 22.04](#on-ubuntu-2204) and [Under WSL](#under-wsl) say what differs there.

## A clone to work in

```bash
git clone https://github.com/OERforge/textbookimprover-ansible.git ~/src/textbookimprover-ansible
```

To run the playbooks from it, use `sh bootstrap.sh --collection ~/src/textbookimprover-ansible`, which runs the clone as it is, or run `ansible-playbook` yourself (README, By hand). Either needs `ansible-core` 2.16 or later; each target's own, from `apt`, is enough.

## The quick checks

`tests/run-all.sh` runs every check whose needs are met and says which it skipped and why (README, Testing). For all of them:

```bash
sudo apt install git python3 python3-venv python3-yaml dash shellcheck
python3 -m venv ~/.local/share/textbookimprover-ansible-dev
~/.local/share/textbookimprover-ansible-dev/bin/pip install ansible-lint==26.11.0 bindep==2.14.0
```

Then run the checks from the clone:

```bash
tests/run-all.sh --no-skip
```

There's no venv to activate: `tests/run-all.sh` puts this one's `bin` first on `PATH` itself when it's there, and says so on its first line, whichever venv is active in the terminal (TextbookImprover's own, say) or none. `TI_TEST_VENV` names a venv somewhere else, and `TI_TEST_VENV=`, empty, leaves `PATH` as it is, as CI's job does. `--no-skip` makes a check that can't run a failure, so the run says what's missing. The bindep check imports bindep, and Ansible for the lookup plugin it checks, with whatever `python3` is first on `PATH`, and skips, saying which it lacks, where either is missing.

Why each tool comes from where it does:

- `ansible-lint` and bindep come from PyPI, at the versions CI uses (`.github/workflows/checks.yml`). Ubuntu 24.04's `apt` has `ansible-lint` 6.17.2, much older, and no bindep at all. pip installs the newest `ansible-core` the venv's Python takes along with `ansible-lint`. That's for linting only; the playbooks run with whichever `ansible-playbook` comes first on `PATH`.
- `dash` and ShellCheck come from `apt`. ShellCheck is 0.9.0 on Ubuntu 24.04, 0.10.0 on Debian 13, and 0.11.0 on Ubuntu 26.04, and its releases differ in what they flag: 0.11.0 passed what 0.9.0 flags. CI runs 24.04's, so a script that passes a newer ShellCheck can still fail there.
- PyYAML comes from `apt` for `util/update-pins.py` outside the venv; inside it, `ansible-lint` brings its own.

## The checks in containers

`tests/run-all.sh --containers` runs the `user` playbook in a fresh container of each image, and `--suites` adds TextbookImprover's suites. Both need Docker:

```bash
sudo apt install docker.io
```

Docker's daemon runs as root. A user in the `docker` group can do anything root can on that machine, so either run the scenarios with `sudo`, or add yourself to the group (`sudo usermod -aG docker "$USER"`, then log in again: under WSL, `wsl --terminate <distribution>` in Windows and open it again) only on a machine where that's acceptable. `id -nG` lists `docker` once the group applies to your shell, and `docker info` then shows the daemon's details rather than an error; `tests/run-all.sh --containers` quotes that error when it can't run. Rootless Podman would avoid it, but the scripts call `docker`, and they haven't been tried with Podman.

With `sudo`, run the scenarios by themselves, naming the images: `sudo tests/run-scenarios.sh ubuntu:24.04 ubuntu:26.04`. `sudo tests/run-all.sh --containers` would run the quick checks as root too, with `sudo`'s own `PATH`, which leaves out the venv, so the bindep and lint checks would be skipped. `sudo` also drops the `TI_TEST_*` variables unless they're given after it (`sudo TI_TEST_PLAYBOOK=developer tests/run-scenarios.sh …`).

What a run needs besides:

- **Images**: `ubuntu:24.04` and `ubuntu:26.04` from Docker Hub unless `TI_TEST_IMAGES` names others, and `debian:13` for Debian. Docker Hub limits anonymous pulls, so a pull may be refused for a while after many.
- **Disk**: the `user` playbook with every part, and the suites' output, came to 3.8 GB in one container. With `TI_TEST_PLAYBOOK=developer`, the full TeX Live alone is 4.9 GB, so check `df` before running two side by side.
- **Time**: on two processors, about 40 minutes for the `user` playbook's three runs and the suites with one Pandoc, and about 55 for the `developer` playbook's.

## On Ubuntu 22.04

The playbooks don't run on Ubuntu 22.04 (the `base` role stops there), but the checks do, and the scenarios run the playbooks in containers of the releases they support. Two things differ from the commands above:

- **ShellCheck**: 22.04's `apt` has ShellCheck 0.8.0, older than the 0.9.0 CI runs. Leave `shellcheck` out of the `apt` line and install ShellCheck 0.9.0 into the venv from PyPI, where [shellcheck-py](https://pypi.org/project/shellcheck-py/) packages it:

  ```bash
  ~/.local/share/textbookimprover-ansible-dev/bin/pip install shellcheck-py==0.9.0.6
  ```

  `tests/run-all.sh` puts the venv first on `PATH`, so its `shellcheck` is the one the checks run. The same line gives Ubuntu 26.04 and Debian 13 the release CI runs.
- **Python 3.10**: `ansible-core` 2.18 and later need Python 3.11, and `ansible-lint` 26.11.0 doesn't take 2.17, so pip installs `ansible-core` 2.16 with it. That's enough for linting; the venv's `ansible-core` doesn't run the scenarios' playbooks, which use each container's own.

With these, the quick checks ran on Ubuntu 22.04 under WSL 2 (2026-11-29), and the checks in containers too, with `docker.io` as below (2026-12-16).

## Under WSL

The quick checks need nothing different under WSL. The checks in containers need a Docker that the WSL distribution can reach, in one of two ways:

- **Docker Desktop** on Windows, with its WSL integration turned on for the distribution (Settings, Resources, WSL integration), which makes `docker` there talk to Docker Desktop's engine. Don't install `docker.io` in the distribution as well. [Docker Desktop's license](https://docs.docker.com/subscription/desktop-license/) makes it free for personal use, education, non-commercial open-source projects, and businesses with fewer than 250 employees and less than $10 million in annual revenue; other use needs a paid subscription.
- **`docker.io`** in the distribution, as above. Its package starts Docker only through systemd: it has a systemd unit and no other start script, on 22.04 and on 24.04. WSL runs systemd only when `/etc/wsl.conf` asks for it, which a distribution installed some time ago may not ([Microsoft's page on systemd in WSL](https://learn.microsoft.com/en-us/windows/wsl/systemd)). `ps -p 1 -o comm=` prints `systemd` when it's running. If it prints `init` instead, put these lines in `/etc/wsl.conf`, making the file if it isn't there (it often isn't), then run `wsl --shutdown` in Windows and open the distribution again:

  ```ini
  [boot]
  systemd=true
  ```

  One command does it where there's no such file yet: `printf '[boot]\nsystemd=true\n' | sudo tee /etc/wsl.conf`. Where there is one, add the lines with an editor (`sudo nano /etc/wsl.conf`) rather than replace it. Then `sudo systemctl enable --now docker` starts Docker, now and at each start, and `docker info` shows the daemon's details where it worked.

`docker.io` this way ran the checks in containers, every check passing, on Ubuntu 22.04 under WSL 3.0.5 (2026-12-16). Docker Desktop hasn't been tried with them.

## New pins

`util/update-pins.py` needs PyYAML, and:

- `gpg` and `gpgv`, to check signatures;
- `curl`, for TeX Live's snapshots;
- npm 10 or later, to add a release of Ace. The Node the `browser_checks` role installs has one.

GitHub's API allows few requests an hour without a token. With `GITHUB_TOKEN` set, the script sends the token to GitHub's API and nowhere else. A token that can only read public repositories is enough.
