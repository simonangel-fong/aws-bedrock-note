# Runbook: High Disk Usage on Linux Hosts

| Field         | Value                                                                              |
| ------------- | ---------------------------------------------------------------------------------- |
| Runbook ID    | RB-INFRA-004                                                                       |
| Service       | Linux EC2 instances (application and database hosts)                               |
| Alert names   | `DiskUsageHigh` (warning, >= 80%), `DiskUsageCritical` (critical, >= 90%)          |
| Severity      | SEV3 at 80%, SEV2 at 90%, SEV1 if the filesystem reaches 100% on a production host |
| Owner         | Platform / SRE team                                                                |
| Last reviewed | 2026-12-01                                                                         |

## 1. Overview

This runbook describes how to diagnose and resolve high disk usage on a Linux host. A full filesystem can crash applications, corrupt databases, stop log writing, and block SSH logins. Act on the warning alert before it becomes critical.

## 2. Impact

- Applications cannot write logs, temp files, or data (errors such as `No space left on device`).
- Databases may stop accepting writes or crash.
- Package installs, deployments, and patching fail.
- At 100% usage, services may fail to restart.

## 3. Prerequisites

- SSH or AWS Systems Manager Session Manager access to the host.
- `sudo` privileges.
- Permission to create EBS snapshots and modify volumes (for escalation).

## 4. Triage

1. Acknowledge the alert and note the hostname, mount point, and current usage.
2. Check whether the alert is on the root volume (`/`) or a data volume (`/var`, `/data`).
3. Check whether usage is growing fast (more than 1% per 10 minutes) or slowly. Fast growth means act immediately.
4. Check recent changes: deployments, config changes, or traffic spikes in the last 24 hours.

## 5. Diagnosis

### 5.1 Confirm usage

```sh
df -hT
```

### 5.2 Check inode exhaustion

A filesystem can be "full" with free space if it has run out of inodes.

```sh
df -i
```

If `IUse%` is near 100%, look for directories with huge numbers of small files (session files, mail queues, temp files).

### 5.3 Find the largest directories

```sh
sudo du -xh / --max-depth=1 2>/dev/null | sort -rh | head -15
# drill down into the largest directory
sudo du -xh /var --max-depth=1 2>/dev/null | sort -rh | head -15
```

### 5.4 Find the largest files

```sh
sudo find / -xdev -type f -size +500M -exec ls -lh {} \; 2>/dev/null
```

### 5.5 Check for deleted files still held open

If `df` shows high usage but `du` totals are much lower, a process is holding deleted files open (often a rotated log).

```sh
sudo lsof +L1 | grep -i deleted
```

### 5.6 Check common culprits

| Location                                | Typical cause                                        |
| --------------------------------------- | ---------------------------------------------------- |
| `/var/log`                              | Unrotated or verbose application logs                |
| `/var/lib/docker`                       | Old images, stopped containers, build cache          |
| `/tmp`, `/var/tmp`                      | Leftover temp files                                  |
| `/var/cache`                            | Package manager cache (`yum`, `apt`)                 |
| `/var/lib/mysql`, `/var/lib/postgresql` | Database growth, binary logs, WAL files              |
| Core dumps                              | `/var/lib/systemd/coredump` or application directory |

## 6. Resolution

Always confirm a file is safe to delete before removing it. Never delete database data files directly.

### 6.1 Clean logs

```sh
# compress or remove old rotated logs
sudo find /var/log -type f -name "*.log.*" -mtime +7 -delete
sudo journalctl --vacuum-time=7d

# force log rotation
sudo logrotate -f /etc/logrotate.conf
```

To truncate a large active log without breaking the writing process:

```sh
sudo truncate -s 0 /var/log/app/app.log
```

### 6.2 Release deleted-but-open files

Restart the process holding the file (preferred) after confirming it is safe to restart:

```sh
sudo systemctl restart <service-name>
```

### 6.3 Clean Docker data

```sh
docker system df
docker system prune -f              # stopped containers, dangling images, unused networks
docker image prune -a --filter "until=168h" -f
```

### 6.4 Clean package caches

```sh
sudo yum clean all        # Amazon Linux / RHEL
sudo apt-get clean        # Debian / Ubuntu
```

### 6.5 Database hosts

- Purge old binary logs or archived WAL files using the database's own tooling, not `rm`.
- Contact the database owner before removing anything under the data directory.

### 6.6 Extend the volume (if data is legitimately growing)

1. Create an EBS snapshot of the volume.
2. Increase the volume size:

   ```sh
   aws ec2 modify-volume --volume-id <vol-id> --size <new-size-gib>
   ```

3. Wait for the modification to reach `optimizing` or `completed`:

   ```sh
   aws ec2 describe-volumes-modifications --volume-ids <vol-id>
   ```

4. Grow the partition and filesystem on the host:

   ```sh
   lsblk
   sudo growpart /dev/nvme0n1 1
   sudo xfs_growfs -d /          # XFS
   # or: sudo resize2fs /dev/nvme0n1p1   # ext4
   ```

## 7. Verification

- `df -h` shows usage below 75% on the affected mount point.
- Applications are writing logs and serving traffic normally.
- The alert returns to OK within two evaluation periods.

## 8. Prevention

- Configure `logrotate` with size and age limits for all application logs.
- Set `journald` limits (`SystemMaxUse=`) in `/etc/systemd/journald.conf`.
- Schedule `docker system prune` on container hosts.
- Keep a warning alert at 80% and a critical alert at 90%, plus an inode alert at 85%.
- Review disk growth trends monthly and right-size volumes ahead of need.

## 9. Escalation

| Condition                           | Action                                                                                  |
| ----------------------------------- | --------------------------------------------------------------------------------------- |
| Cannot free space within 30 minutes | Escalate to the Platform / SRE on-call                                                  |
| Database host affected              | Page the database on-call                                                               |
| Filesystem at 100% on production    | Declare SEV1 and open an incident channel                                               |
| Unknown cause of rapid growth       | Escalate to the application owner and security team (possible runaway process or abuse) |

## 10. Related runbooks

- RB-INFRA-001: High CPU Usage
- RB-INFRA-002: High Memory Usage
- RB-INFRA-007: Expand an EBS Volume
