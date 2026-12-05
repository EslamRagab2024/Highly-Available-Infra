# Jenkins with the tools the pipelines need: Terraform, Ansible, AWS CLI and the Docker CLI.
FROM jenkins/jenkins:lts-jdk17

USER root

ARG TERRAFORM_VERSION=1.12.2
ARG DOCKER_CLI_VERSION=27.3.1

RUN apt-get update \
 && apt-get install -y --no-install-recommends unzip curl git openssh-client jq ca-certificates \
      python3 python3-venv python3-pip \
 && rm -rf /var/lib/apt/lists/*

# Terraform
RUN curl -fsSL "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" -o /tmp/terraform.zip \
 && unzip /tmp/terraform.zip -d /usr/local/bin \
 && rm /tmp/terraform.zip

# AWS CLI v2
RUN curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o /tmp/awscliv2.zip \
 && unzip -q /tmp/awscliv2.zip -d /tmp \
 && /tmp/aws/install \
 && rm -rf /tmp/aws /tmp/awscliv2.zip

# Docker CLI only (the daemon is the VM's, through the mounted socket)
RUN curl -fsSL "https://download.docker.com/linux/static/stable/x86_64/docker-${DOCKER_CLI_VERSION}.tgz" | tar -xz -C /tmp \
 && mv /tmp/docker/docker /usr/local/bin/docker \
 && rm -rf /tmp/docker

# Ansible and the collections used by ansible/
RUN python3 -m venv /opt/ansible \
 && /opt/ansible/bin/pip install --no-cache-dir ansible boto3 \
 && ln -s /opt/ansible/bin/ansible* /usr/local/bin/ \
 && /opt/ansible/bin/ansible-galaxy collection install community.docker ansible.posix --collections-path /usr/share/ansible/collections

COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt

USER jenkins
