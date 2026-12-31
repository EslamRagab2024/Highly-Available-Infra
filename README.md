# Highly Available AWS Infrastructure with Terraform, Ansible and Prometheus/Grafana

A two-tier web application on AWS built to **keep serving traffic when a server or an Availability Zone is unavailable**. Everything is code: Terraform provisions the infrastructure, Ansible configures the monitoring stack, and every change to the Terraform state sends an e-mail.

![Architecture](docs/ArchitectureHA.drawio.png)

The source of the diagram is `docs/architecture.drawio` (open it with https://app.diagrams.net).

## What it does

- **Two environments from the same code**: `dev` and `prod` are Terraform **workspaces**, each with its own `.tfvars` file. `dev` is small and cheap (1 app server, single-AZ database). `prod` is highly available.
- **High availability (prod)**: 2 Availability Zones, an Application Load Balancer, an Auto Scaling Group (min 2, max 3, target tracking on 50% CPU), RDS PostgreSQL Multi-AZ, Redis with a replica, and one NAT instance per AZ.
- **Private by default**: app servers, database and cache live in private subnets. SSH goes through a bastion host that only accepts your IP.
- **No secrets in Git**: the database password is stored in SSM Parameter Store (SecureString) and read by the app through its IAM role.
- **Monitoring and alerts**: Prometheus, Alertmanager, Grafana and the blackbox exporter, with alerts delivered to Slack.
- **State governance**: Terraform state lives in a versioned, encrypted S3 bucket with locking. Each state change triggers S3 event -> Lambda -> SES and sends an e-mail saying which environment changed and when.

## Stack

| Area | Tools |
|---|---|
| Infrastructure as code | Terraform (modules, workspaces, S3 backend with lock file) |
| Configuration | Ansible (roles, Jinja templates, Vault) |
| CI/CD | Jenkins pipeline (plan, manual approval, apply, Ansible monitoring stage) |
| Compute and network | VPC, subnets, IGW, route tables, security groups, ALB, Auto Scaling Group, NAT instances |
| Data | RDS PostgreSQL, ElastiCache Redis |
| Monitoring | Prometheus, Alertmanager, Grafana, blackbox exporter, node exporter, Slack |
| Serverless | S3 event notifications, Lambda (Python), SES |
| App | Python / Flask in a Docker container |

## Repository layout

```
bootstrap/    run once, local state: state bucket, SES identities, Lambda, S3 notification
terraform/    root module + modules/ (network, security, nat, compute, alb, app_asg,
              database, cache, secrets, monitoring) + environments/{dev,prod}.tfvars
ansible/      roles: common, docker, node_exporter, monitoring
app/          Flask app, Dockerfile (with a test stage) and pytest tests
scripts/      terraform-env.sh (init, workspace, tfvars), wait-instance-refresh.sh
docs/         architecture diagram and screenshots
```

## Monitoring and alerting

Grafana is provisioned from code. It shows running instances, health per Availability Zone, CPU, requests per second and latency per instance.

![Grafana dashboard](docs/grafana.png)

Alertmanager sends firing and resolved alerts to Slack.

![Slack alert](docs/alert-slack.png)

Prometheus discovers the app servers automatically through EC2 service discovery (tags), so servers created by the Auto Scaling Group are monitored without any change.

## CI/CD with Jenkins

The `infra-pipeline` runs Terraform for the chosen environment: plan, manual approval, apply, then the Ansible monitoring stage. Credentials (AWS keys, DB password, Slack webhook, Grafana password) are stored in Jenkins and never in the repository. The screenshots below are the `prod` run: Ansible finished with `failed=0` and `unreachable=0`.

![Ansible recap in Jenkins](docs/jenkins-ansible-recap.png)

![Jenkins pipeline finished successfully](docs/jenkins-pipeline-success.png)

## State governance

Every change to the Terraform state in S3 triggers a Lambda function that sends an e-mail through SES (sender addresses hidden in the screenshot).

![State change e-mails](docs/state-change-emails.png)

## Deployment status

| Part | Status |
|---|---|
| Terraform: `dev` and `prod` environments | Deployed and tested on AWS (traffic spread over two AZs, database and cache reachable from both app servers) |
| App image | Built and pushed to Docker Hub, running on the Auto Scaling Group |
| Ansible monitoring (Prometheus, Grafana, Alertmanager) | Deployed, all targets `up` |
| Slack alerts | Firing and resolved messages received |
| State governance (S3 -> Lambda -> SES) | E-mail received after each change |
| Jenkins `infra-pipeline` | `prod` applied through the pipeline (plan, approval, apply), followed by the Ansible monitoring stage (`failed=0`, `unreachable=0`) |
| Jenkins `app-pipeline` (rolling app release) | Planned next step |

## How to run it

Requirements: an AWS account with credentials configured, Terraform >= 1.11, Ansible, Docker.

```bash
# 1. Once: state bucket, SES identities (click the verification e-mail), Lambda
cd bootstrap && cp terraform.tfvars.example terraform.tfvars   # your e-mails
terraform init && terraform apply
export TF_STATE_BUCKET=$(terraform output -raw state_bucket)
cd ..

# 2. Build and push the app image
docker build -t <dockerhub-user>/ha-demo-app:1 app && docker push <dockerhub-user>/ha-demo-app:1

# 3. Pick an environment (dev or prod)
export TF_VAR_db_password='<letters and digits, 12+ chars>'
export TF_VAR_admin_cidrs="[\"$(curl -s https://checkip.amazonaws.com)/32\"]"
export TF_VAR_app_image='<dockerhub-user>/ha-demo-app:1'
scripts/terraform-env.sh prod plan
scripts/terraform-env.sh prod apply

# 4. Monitoring (Prometheus, Grafana, Alertmanager -> Slack)
cd ansible
cp group_vars/all/vault.yml.example group_vars/all/vault.yml   # Slack webhook, Grafana password
ansible-vault encrypt group_vars/all/vault.yml
ansible-galaxy collection install -r requirements.yml
ansible-playbook site.yml --ask-vault-pass
```

Grafana and Prometheus listen on localhost only. Open Grafana through an SSH tunnel via the bastion.

When you are done: `scripts/terraform-env.sh prod destroy`. The prod environment costs money while it runs.

## Problems I hit and how I solved them

- **NAT instance killed by the kernel (OOM).** On a 1 GB instance `dnf` was killed while installing packages, so the NAT never got configured and the private servers had no internet. Fixed by adding swap and replacing `iptables-services` with `nft`, which is already in RHEL 9. Terraform now recreates the NAT when its script changes (`user_data_replace_on_change`).
- **Terraform apply interrupted by a network drop.** The load balancer, database and Redis were created, but Terraform marked them *tainted* and would have rebuilt them. I checked their real state with the AWS CLI and used `terraform untaint`, so the next apply only created what was missing.
- **Invalid RDS password.** RDS rejects `/`, `@`, `"` and spaces. The apply stopped half way and resumed cleanly because the state recorded what already existed.
- **New AWS region blocked by account validation.** EC2 returned `PendingVerification` in a region the account had never used. I destroyed the partial stack first (so no resources were orphaned), then moved `prod` to another region by changing a single variable.
- **SSH suddenly refused.** My public IP had changed and no longer matched the `admin_cidrs` allowed by the bastion security group. Updating the variable and applying fixed it.

- **Server ignored its startup script.** `user_data` only runs as a script when the very first line is `#!/bin/bash`. A comment above the shebang made cloud-init skip it, so the app never started and the load balancer returned 502. The boot log (`aws ec2 get-console-output`) showed it; moving the shebang to line 1 fixed it.
- **Wrong Terraform output.** `alb_dns_name` returned the load balancer ARN because the module used `.arn` instead of `.dns_name`. Found when `curl` against the "DNS name" failed.
- **Jenkins failed on a stale workspace.** After the state bucket was recreated, the Jenkins workspace still held `.terraform/environment` pointing to a workspace that no longer existed. `scripts/terraform-env.sh` now removes that file before `terraform init`.
- **Tools missing for the `jenkins` user.** The pipeline could not find the `aws` CLI (PATH) or the Ansible collections. I added `/usr/local/bin` to Jenkins' PATH and installed pinned collections for that user, because the newest versions need a newer ansible-core.

## Known limitations

- The bastion host and the monitoring server are single instances to keep the lab inside a small budget. Losing their Availability Zone loses SSH access or dashboards, not the website. They could become Auto Scaling Groups of one.
- The app is served over plain HTTP. With a domain, an ACM certificate and an HTTPS listener would be added.
- Jenkins runs directly on a VM, not in a managed setup. The infrastructure pipeline is working; the application release pipeline (test, build, push, rolling deploy) is the next step.