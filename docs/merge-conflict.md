# Planned merge conflict

The two feature worktrees started from commit 184ad22. Monitoring and security
both changed the same Operations line in README.md. After
[PR #1](https://github.com/AyushC-0/DevOps_Endterm/pull/1) merged, the security feature
was pushed and [PR #2](https://github.com/AyushC-0/DevOps_Endterm/pull/2) opened.
Merging origin/main into feature/security-hardening produced a genuine content conflict.

## Before resolution

The command exited 1, and the UU status identified the unmerged README. Actual output:

```text
$ git merge origin/main
Auto-merging README.md
CONFLICT (content): Merge conflict in README.md
Automatic merge failed; fix conflicts and then commit the result.
git merge exit: 1
$ git status --short
UU README.md
A  configs/devopsapp-monitor.service
A  configs/devopsapp-monitor.timer
M  docs/WORKLOG.md
A  docs/architecture.dot
A  docs/architecture.md
A  docs/architecture.svg
A  docs/evidence/03-monitoring.txt
A  docs/monitoring.md
A  docs/request-lifecycle.md
A  scripts/healthcheck.sh
A  scripts/setup.sh
$ git diff -- README.md
diff --cc README.md
index 1c3092d,c931d59..0000000
--- a/README.md
+++ b/README.md
@@@ -10,6 -10,6 +10,10 @@@ Client → nginx (80 → 443) → Gunic
  
  ## Operations
  
++<<<<<<< HEAD
 +Use key-only SSH for administration and maintain the restricted UFW inbound policy.
++=======
+ Monitor resource thresholds and the HTTPS health endpoint with the scheduled healthcheck.
++>>>>>>> origin/main
  
  See [the deployment plan](docs/PLAN.md) and [work log](docs/WORKLOG.md).
$ cat README.md
# DevOps Endterm — Flask deployment

A reproducible Ubuntu server deployment of a small Flask application using Gunicorn,
systemd, nginx and TLS. The project demonstrates service management, networking,
security, automation, monitoring and GitHub collaboration.

## Architecture

Client → nginx (80 → 443) → Gunicorn (127.0.0.1:8000) → Flask

## Operations

<<<<<<< HEAD
Use key-only SSH for administration and maintain the restricted UFW inbound policy.
=======
Monitor resource thresholds and the HTTPS health endpoint with the scheduled healthcheck.
>>>>>>> origin/main

See [the deployment plan](docs/PLAN.md) and [work log](docs/WORKLOG.md).
```

## Manual resolution

Both operational requirements matter. The Git Agent removed the conflict markers and
combined both sentences in one line, retaining SSH/UFW guidance and resource/HTTPS
monitoring guidance. The README was staged and the unmerged-file query returned no paths.

```text
$ git diff --cached -- README.md
diff --git a/README.md b/README.md
index 1c3092d..8b02330 100644
--- a/README.md
+++ b/README.md
@@ -10,6 +10,6 @@ Client → nginx (80 → 443) → Gunicorn (127.0.0.1:8000) → Flask
 
 ## Operations
 
-Use key-only SSH for administration and maintain the restricted UFW inbound policy.
+Use key-only SSH and maintain the restricted UFW inbound policy; monitor resource thresholds and the HTTPS health endpoint with the scheduled healthcheck.
 
 See [the deployment plan](docs/PLAN.md) and [work log](docs/WORKLOG.md).
$ git status --short
M  README.md
A  configs/devopsapp-monitor.service
A  configs/devopsapp-monitor.timer
M  docs/WORKLOG.md
A  docs/architecture.dot
A  docs/architecture.md
A  docs/architecture.svg
A  docs/evidence/03-monitoring.txt
A  docs/monitoring.md
A  docs/request-lifecycle.md
A  scripts/healthcheck.sh
A  scripts/setup.sh
$ git diff --name-only --diff-filter=U
```

The resolution is recorded as a merge commit on feature/security-hardening and
reviewable in PR #2.
