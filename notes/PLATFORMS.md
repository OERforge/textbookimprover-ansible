# Platforms

What's known about each distribution the collection supports or may support, and how each fact is known: "measured" means run on that release, in a container built from its own package archive, on the date given; "read" means taken from a page or a package index and not tried.

## Ubuntu 24.04 LTS (noble)

- **ansible-core** from `apt`: 2.16.3, which ran the `user` playbook (measured 2026-11-19). It's the oldest ansible-core the collection is tested with, so `meta/runtime.yml` asks for 2.16 or later.
- **Python**: 3.12.3, with `python3-yaml`, `python3-html5lib`, `python3-lxml`, `python3-pypdf`, and `python3-pil` from `apt` importing (measured 2026-11-19). The Python packages are in `universe`.
- **bindep's platform atoms** (`ubuntu`, `ubuntu-noble`, `ubuntu-24`, `ubuntu-24.04`, `dpkg`, `base-py3`) are the lookup plugin's from Ansible's facts (measured 2026-11-19, bindep 2.14.0).
- **Java**: OpenJDK 17, 21, and 25 (measured 2026-11-13).
- **Node**: 18.19.1, too old for Ace, which needs 20 (measured 2026-11-14).
- **Pandoc** from `apt` is 3.1.3, which TextbookImprover refuses; the collection installs Pandoc's own releases.
- **TeX Live** from `apt` is 2023's; TextbookImprover needs LaTeX 2026-06-01 or later, so the collection installs TinyTeX or TeX Live itself.
- **bubblewrap** 0.9.0, in `main`. Its AppArmor profile, `bwrap-userns-restrict`, is an extra profile in `apparmor-profiles`, under `/usr/share/apparmor/extra-profiles/`, which nothing loads until it's copied into `/etc/apparmor.d/` (read in the packages, 2026-11-19). The profile's own comment says it's for a system that restricts user namespaces, which `/proc/sys/kernel/apparmor_restrict_unprivileged_userns` gives as 1, so the `sandbox` role loads it only there. Inside a container AppArmor can't be seen (`/sys/kernel/security/apparmor/` isn't there), so the role's copy and load were tried there against stand-ins for the kernel's two files and `apparmor_parser` (measured 2026-11-29), not on a machine running Ubuntu itself.
- **setuptools** 68.1.2 from `apt` needs `python3-wheel` to build a wheel (`invalid command 'bdist_wheel'` without it, building bagit-python 1.9.0); 26.04's and Debian 13's 78.1.1 build one without it (measured 2026-11-29). setuptools-scm is 8.0.4.

## Ubuntu 26.04 LTS (resolute)

- **ansible-core** from `apt`: 2.20.1, which ran the `user` playbook (measured 2026-11-19).
- **Python**: 3.14.4, with the same five packages from `apt` importing (measured 2026-11-19). ansible-core 2.20.1 warns when it has to discover the Python itself, so the playbooks name `/usr/bin/python3`.
- **bindep's platform atoms** (`ubuntu`, `ubuntu-resolute`, `ubuntu-26`, `ubuntu-26.04`, `dpkg`, `base-py3`) are the lookup plugin's from Ansible's facts (measured 2026-11-19, bindep 2.14.0).
- **Java**: OpenJDK 17, 21, and 25 (measured 2026-11-13).
- **Node**: 22.22.1, but `npm` 9.2.0, older than the 10 Ace asks for, and `apt install nodejs npm` would install 382 packages (measured 2026-11-20). So Node comes from its own release, as on 24.04.
- **TeX Live** from `apt` is 2025's (measured 2026-11-13), still too old.
- **bubblewrap** 0.11.1, in `main`; the `apparmor` package itself installs `bwrap-userns-restrict` in `/etc/apparmor.d/` (read in the packages, 2026-11-19).

## Debian 13 (trixie)

Measured 2026-11-19 on 13.7, built with `debootstrap --variant=minbase` from `deb.debian.org` (its Release file signed by Debian's archive key), in a container.

- **Release**: `/etc/os-release` says `VERSION_ID="13"`, where `/etc/debian_version` says `13.7`. Ansible's `distribution_version` is the second, `distribution_major_version` the first; bindep's platform atoms use the first (`platform:debian-13`, never `debian-13.7`), and so does the lookup plugin.
- **ansible-core**: 2.19.11, from `apt`.
- **Python**: 3.13.5.
- **Java**: OpenJDK 21 (21.0.12), and 25; not 17 (read). Hence `openjdk-21-jre-headless` in `bindep.txt`.
- **Node**: 20.19.2 with Debian's security updates, but `npm` 9.2.0, and `apt install nodejs npm` would install 382 packages (measured 2026-11-20). So Node comes from its own release.
- **`gpgv`**: not installed with `apt`, which checks the archive with Sequoia's `sqv` on Debian 13; Ubuntu's `apt` still brings `gpgv`. Hence `gpgv [platform:dpkg]` in `bindep.txt`, since the roles check signatures with it.
- **User namespaces**: not restricted by AppArmor as Ubuntu restricts them, by default (read).
- **WSL**: not yet tried (`wsl --install Debian`).

## The archive suite's checkers, on all three

- **bagit-python** and **rocrate-validator** aren't packaged in `apt` on any of the three (measured 2026-11-29), so they come from PyPI. bagit-python 1.9.0 has only a source release; rocrate-validator 0.14.0 needs Python 3.10 or later and 31 other packages, all with wheels, at the same versions under 3.12, 3.13, and 3.14.
- **rocrate-validator's cache** (`rocrate-validator cache warm`) asked for 16 addresses on 2026-11-29; with them cached, the archive suite's crate checks passed with the network refused (measured on Ubuntu 24.04). Three of the 16, for other profiles than RO-Crate's (Workflow Testing, ISA, and Workflow RO-Crate), were refused by this test network, and it exits 1 when any is.
- **bubblewrap** in a container under Docker's default seccomp profile can't make its namespaces ("No permissions to create a new namespace"), on all three (measured 2026-11-29).

## The browser checks, on all three

Measured 2026-11-20 with Playwright 1.65.2 and its headless Chromium 159.0.8154.6, in containers of each release.

- **Playwright's driver** is a Node binary of its own, which needs `libatomic1`; a minimal image lacks it, and nothing starts without it ("libatomic.so.1: cannot open shared object file").
- **Playwright's platform names**: `ubuntu24.04-x64`, `ubuntu26.04-x64`, and `debian13-x64`, each officially supported by 1.65.2. Its lists of packages for the headless Chromium are the same on the three, but that Debian's has no `xfonts-cyrillic`; `bindep.txt` has them, less Xvfb, which only a browser with a window uses.
- **Chromium's sandbox**: in a container under Docker's default seccomp profile, neither Chromium's sandbox nor the check's own namespaces start ("unshare: Operation not permitted"), and `--wcag` says so and goes on; with `--security-opt seccomp=unconfined --security-opt apparmor=unconfined`, on 24.04, both started. Not yet tried on a machine running Ubuntu itself, where AppArmor restricts unprivileged user namespaces.

## The developer playbook, on all three

Measured 2026-11-20 in containers of each release.

- **LibreOffice** from `apt`'s `libreoffice-impress`: 24.2.7.2 on Ubuntu 24.04, 26.2.6.3 on 26.04, and 25.2.3.2 on Debian 13.
- **fontTools and python-docx** from `apt` on all three, under their `python3-` names.
- **Python 3.9.25** from uv 0.13.9, the same build on all three, since uv brings its own.
- **TeX Live's mirror**: CTAN's mirror service (`mirror.ctan.org`) sends each request to a mirror near the asker, a different one from one request to the next, so a network that allows only named hosts needs `tex_repository` set to one it allows, with `tex_snapshot: latest`. With a date, the only host is `texlive.info`, which answers a download by Ansible's `get_url` or Python's `urllib` with a page refusing it, with status 200, and lets `curl` through; the role and `util/update-pins.py` download from it with `curl`, and `tlmgr` uses `curl` too.
- **TextbookImprover's suites** at `main` (459273a) on 26.04 with the full TeX Live: all passed, with one skip, `setpriv` as root, which only a run as root can check.

## `bootstrap.sh`, on all three

Measured 2026-11-20 in containers of each release, starting from a minimal image with `sudo` and `ca-certificates` and nothing else of what it needs.

- **ansible-core and git from `apt`**, with `--no-install-recommends`: then the `user` playbook, with everything on, made 59 changes on each release and none on the second run or with `--user-only`, and the `developer` playbook on Ubuntu 26.04 70 and then none, as from a hand-typed command; on Ubuntu 24.04, TextbookImprover's suites passed afterward with the 16 skips of what the `user` profile leaves out. Run as a user whose `sudo` asks for a password, at a terminal `script` gave it, it asked once; as a user whose `sudo` needs none, with no terminal, it asked nothing.
- **The password on standard input**: ansible-core reads `--become-password-file -` from standard input and trims only the line's end, in 2.16.3 as in 2.22.0 (read in each one's source). Given `/dev/stdin` instead, 2.16.3 resolves the path to the pipe's name under `/proc` and stops, saying there's no such file (measured on Ubuntu 24.04).
- **Telling whether `sudo` needs a password**: `sudo -k -n true` succeeds where it needs none and fails where it needs one (measured on Ubuntu 24.04 and 26.04), and `-k` sets aside a password given moments before in the same terminal, which would otherwise make it succeed (read in `sudo`'s manual). An account that isn't allowed to use `sudo` is told so once its password is given (`… is not in the sudoers file`, measured on Ubuntu 26.04).

## The Red Hat family, later

Read, not installed, except where it says so.

- **Python packages**: pypdf isn't in EPEL, and EPEL 9's pikepdf is 2.16.1, so those two would come from `pip`.
- **Java** 21 alone on EL 10; **LibreOffice** gone from RHEL 10.
- **Chromium**: 17 libraries missing on Rocky Linux 10.2's base image (measured 2026-11-11), all in BaseOS and AppStream by one report.
- **ansible-core**: 2.22 needs Python 3.13 and 2.21 needs 3.12 (read from PyPI, 2026-11-14), so on EL 9, whose Python is 3.9, a local play needs an older ansible-core or a newer Python.
