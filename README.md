# Highly Available AWS Infrastructure: Terraform + Jenkins + Ansible + Monitoring

A two-tier web application on AWS, built so that **it survives failures**, and **proved** with chaos drills.

- **Terraform**: one module per component (network, security, nat, compute, alb, app_asg, database, cache, secrets, monitoring). Two environments through **workspaces** (`dev` in us-east-1, `prod` in eu-central-1) and one `.tfvars` file each.
- **High availability (prod)**: 2 AZs, Application Load Balancer, Auto Scaling Group (min 2, max 3, scales on CPU 50%), RDS Multi-AZ, Redis with a replica, a NAT instance per AZ.
- **Jenkins** (on your own VM): `Jenkinsfile.infra` (parameter `ENV`) and `Jenkinsfile.app` (test, build, push, rolling deploy).
- **Ansible**: configures the bastion and the monitoring server (Prometheus, Alertmanager, Grafana, blackbox exporter, node exporter).
- **Slack**: alerts from Alertmanager.
- **State governance**: Terraform state in S3 (versioned, encrypted, with lock file). Every state change triggers **S3 event, Lambda, SES e-mail**.
- **Chaos drills**: `chaos/`.

> **Status: written and statically checked, NOT yet run against a real AWS account.** Expect to fix small things on the first `apply`. Read "Costs" before you start.

Architecture diagram: open `docs/architecture.drawio` in https://app.diagrams.net

## Layout
```
bootstrap/    run once, local state: state bucket, SES identities, Lambda, S3 notification
terraform/    root + modules/ + environments/{dev,prod}.tfvars
ansible/      roles: common, docker, node_exporter, monitoring
app/          Flask app (+ Dockerfile with a test stage, pytest)
jenkins/      Jenkins image (Terraform, Ansible, AWS CLI, Docker CLI) + the two Jenkinsfiles
scripts/      terraform-env.sh (init/workspace/tfvars), wait-instance-refresh.sh
chaos/        drill scripts and results template
```

## 1. Bootstrap (once)
```bash
cd bootstrap
cp terraform.tfvars.example terraform.tfvars     # your sender/recipient e-mails
terraform init && terraform apply
```
Then **open both e-mails from AWS SES and click the verification link** (SES sandbox needs sender and recipient verified).
Save the output `state_bucket`.

## 2. Deploy an environment by hand
```bash
export TF_STATE_BUCKET=<state_bucket>
export TF_VAR_db_password='<letters and digits only, 12+ chars>'
export TF_VAR_admin_cidrs='["<your-public-ip>/32"]'
export TF_VAR_app_image='<dockerhub-user>/ha-demo-app:1'    # build and push app/ first (see below)
scripts/terraform-env.sh dev plan
scripts/terraform-env.sh dev apply
```
Terraform prints the bastion IP (local-exec) and writes `ansible/inventory.ini`.

Build the image the first time:
```bash
docker build -t <user>/ha-demo-app:1 app && docker push <user>/ha-demo-app:1
```

## 3. Monitoring (prod)
```bash
cp ansible/group_vars/all/vault.yml.example ansible/group_vars/all/vault.yml   # slack_webhook_url, grafana_admin_password
ansible-vault encrypt ansible/group_vars/all/vault.yml
cd ansible && ansible-galaxy collection install -r requirements.yml
ansible-playbook site.yml --ask-vault-pass
```
Grafana and Prometheus listen on localhost only. Open Grafana through the bastion:
```bash
cd terraform && terraform workspace select prod
eval "$(terraform output -raw grafana_tunnel_command)"      # then http://localhost:3001
```

## 4. Jenkins
```bash
cd jenkins && docker compose up -d --build        # http://<vm-ip>:8080
```
Credentials to create (Manage Jenkins, Credentials): `aws-credentials` (username/password = access key id/secret), `tf-state-bucket`, `db-password`, `admin-cidrs` (secret text, e.g. `["1.2.3.4/32"]`), `slack-webhook`, `grafana-password`, `dockerhub` (username/password).
Create two Pipeline jobs from SCM: `jenkins/Jenkinsfile.infra` and `jenkins/Jenkinsfile.app`. The Jenkins VM needs to reach the bastion over SSH (your `admin_cidrs` must include its public IP).

## 5. Chaos
See `chaos/README.md`.

## Application endpoints
`/` instance id and AZ, `/health`, `/db`, `/cache`, `/load?seconds=N` (burns CPU, for the scale-out drill), `/crash` (needs `ENABLE_CHAOS=true`), `/metrics`.

## Security notes
- No secrets in Git: the DB password is passed as `TF_VAR_db_password`, stored in SSM Parameter Store (SecureString), read by the instances through their IAM role.
- App and database are in private subnets; SSH only through the bastion; SSM Session Manager is enabled as a second way in.
- IMDSv2 required, EBS encrypted, S3 state bucket private and versioned.
- The Terraform state still contains the DB password (as every Terraform state does): that is why the bucket is private and every change e-mails you.

## Costs (important)
Prod runs about 2-3 app servers, 2 NAT instances, bastion, monitoring server, Multi-AZ RDS, 2 Redis nodes, and an ALB. The cost figures I gave are estimates, check the AWS Pricing pages. **Run a session, then `scripts/terraform-env.sh <env> destroy`.** Never leave prod running overnight. Create an AWS Budget alert first.

## Known limits
- Bastion and monitoring are single instances (documented design choice; could become Auto Scaling Groups of 1).
- Free-plan accounts may restrict instance types or Multi-AZ; if `apply` is refused, change `instance_type`/`db_multi_az` in the tfvars.
- The app listens on plain HTTP (no domain/certificate). With a domain, add ACM and an HTTPS listener.
