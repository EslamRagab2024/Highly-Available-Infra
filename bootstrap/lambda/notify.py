"""Sends an email through SES when a Terraform state file changes in S3."""
import os
import urllib.parse

import boto3

ses = boto3.client("ses")


def handler(event, context):
    sent = 0
    for record in event.get("Records", []):
        bucket = record["s3"]["bucket"]["name"]
        key = urllib.parse.unquote_plus(record["s3"]["object"]["key"])
        size = record["s3"]["object"].get("size", 0)
        version = record["s3"]["object"].get("versionId", "n/a")
        when = record.get("eventTime", "unknown time")

        # Keys look like env:/prod/secure-infra/terraform.tfstate; the second part is the workspace.
        parts = key.split("/")
        environment = parts[1] if key.startswith("env:/") and len(parts) > 2 else "default"

        body = (
            "The Terraform state changed, which means infrastructure was applied or destroyed.\n\n"
            f"Environment: {environment}\n"
            f"Object:      s3://{bucket}/{key}\n"
            f"Version:     {version}\n"
            f"Size:        {size} bytes\n"
            f"Time (UTC):  {when}\n\n"
            "Compare versions in the bucket to see what changed."
        )
        ses.send_email(
            Source=os.environ["SENDER"],
            Destination={"ToAddresses": [os.environ["RECIPIENT"]]},
            Message={
                "Subject": {"Data": f"[terraform] state changed: {environment}"},
                "Body": {"Text": {"Data": body}},
            },
        )
        sent += 1
    return {"emails_sent": sent}
