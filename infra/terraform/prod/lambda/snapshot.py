"""Daily snapshot of the FitOps PROD root disk (#660680, DR-30).

Started by EventBridge Scheduler at 19:00 Dhaka on working days (backup.tf).
1. Finds the root disk by its Name tag (the server is not changed).
2. Creates a snapshot tagged Name/Owner/Project/Environment.
3. Deletes older snapshots with the same Name and Owner tags, keeping the newest KEEP (3).
"""
import datetime
import os

import boto3

VOLUME_NAME = os.environ["VOLUME_NAME"]      # trainee-30251-fitops-ebs-root-01
SNAPSHOT_NAME = os.environ["SNAPSHOT_NAME"]  # trainee-30251-fitops-snap-root
OWNER = os.environ["OWNER"]                  # trainee-30251
PROJECT = os.environ.get("PROJECT", "fitops")
KEEP = int(os.environ.get("KEEP", "3"))

ec2 = boto3.client("ec2")


def handler(event, context):
    vols = ec2.describe_volumes(Filters=[
        {"Name": "tag:Name", "Values": [VOLUME_NAME]},
        {"Name": "tag:Owner", "Values": [OWNER]},
    ])["Volumes"]
    if len(vols) != 1:
        raise RuntimeError(f"expected 1 volume named {VOLUME_NAME}, found {len(vols)}")
    volume_id = vols[0]["VolumeId"]

    day = datetime.datetime.now(datetime.timezone(datetime.timedelta(hours=6))).strftime("%Y-%m-%d")
    snap = ec2.create_snapshot(
        VolumeId=volume_id,
        Description=f"{SNAPSHOT_NAME} {day} (daily, keep {KEEP})",
        TagSpecifications=[{"ResourceType": "snapshot", "Tags": [
            {"Key": "Name", "Value": SNAPSHOT_NAME},
            {"Key": "Owner", "Value": OWNER},
            {"Key": "Project", "Value": PROJECT},
            {"Key": "Environment", "Value": "prod"},
            {"Key": "CreatedBy", "Value": "lambda-snapshot"},
        ]}],
    )
    print(f"created {snap['SnapshotId']} of {volume_id} ({day})")

    snaps = ec2.describe_snapshots(OwnerIds=["self"], Filters=[
        {"Name": "tag:Name", "Values": [SNAPSHOT_NAME]},
        {"Name": "tag:Owner", "Values": [OWNER]},
    ])["Snapshots"]
    snaps.sort(key=lambda s: s["StartTime"], reverse=True)
    deleted = []
    for old in snaps[KEEP:]:
        ec2.delete_snapshot(SnapshotId=old["SnapshotId"])
        deleted.append(old["SnapshotId"])
    print(f"kept {min(len(snaps), KEEP)}, deleted {deleted or 'none'}")
    return {"created": snap["SnapshotId"], "volume": volume_id, "deleted": deleted}
