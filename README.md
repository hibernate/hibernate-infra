# Hibernate infrastructure

## What is this?

This repository contains the infrastructure configuration for Hibernate:
Continuous Integration and website.

- `ansible/` — Ansible playbooks for Jenkins CI and website nodes
- `terraform/github/` — GitHub organization settings
- `terraform/runs-on-commonhaus/` — RunsOn Fleet on the CommonHaus AWS account
- `terraform/runs-on-ibm/` — RunsOn Fleet on the IBM AWS account

## GitHub organization settings

### Plan and apply through GitHub Actions

Pull requests run Terraform formatting and validation. To make a live change,
dispatch **GitHub organization Terraform** from `main`. Read the plan at the private
S3 location in the job summary before approving the apply deployment. For initial
adoption, check that the plan imports the 27 runner properties, five policy resources, and six variables and proposes zero
remote changes. The apply job verifies and uses the saved binary plan.

Configure the following before dispatching the workflow:

- Create the `github-terraform-plan` and `github-terraform-apply` environments
  in this repository. Restrict both to `main`. Require maintainer review on apply
  and enable prevention of self-review.
- Install two dedicated GitHub Apps on this repository. Grant organization
  **Custom properties**, **Actions policies**, and **Variables** permissions:
  read for the plan App and read/write for the apply App. Store each App's PEM
  private key as a separate plaintext secret in AWS Secrets Manager in
  `us-east-2`. Each trusted job retrieves its own key to mint a short-lived
  installation token. Protect changes to the workflow and local composite action
  through branch review.
- Create a separate AWS IAM role for each environment. Restrict its GitHub OIDC
  trust to this repository and the matching environment, with audience
  `sts.amazonaws.com`. Grant each role read access to its own App key. Both
  roles need S3 state read and lock acquisition/release for
  `github/terraform.tfstate` in the CommonHaus state bucket. Grant state write
  to apply, plan upload under `github/plans/` to plan, and plan download to
  apply and reviewers. Configure short S3 retention for the plans, including
  noncurrent versions. Plans can contain organization variable values.
- Set the environment variables `TF_AWS_ROLE`, `TF_APP_CLIENT_ID`, and
  `TF_APP_KEY_SECRET` under **Settings → Environments → Environment variables**
  to the corresponding role ARN, App client ID, and Secrets Manager secret name.

### Local Terraform setup

Use Terraform 1.10 or later, the CommonHaus AWS profile for state access, and a
`GITHUB_TOKEN` with the Hibernate organization's **Custom properties** permission
(read for planning, read and write for applying).

```shell
cd terraform/github
export AWS_PROFILE=commonhaus-hibernate
aws sso login --profile "$AWS_PROFILE"
terraform init
```

Run `terraform plan -out=tfplan`, review the changes, then run
`terraform apply tfplan` and remove the saved plan.

### Actions runner assignments

Edit the workload-to-runner map in [runner-assignments.tf](terraform/github/runner-assignments.tf)
to change the default for every repository that inherits that property. Repositories
with an explicit value keep their assignment. Check which jobs consume the property
before changing it. See [CI_RUNNERS.md](https://github.com/hibernate/.github/blob/main/CI_RUNNERS.md)
for runner selection and workflow examples.

Removing a map entry proposes deleting the organization property.

### Actions policies and variables

Set `actions` in `terraform/github/actions.auto.tfvars.json` using the input
schema in [actions.tf](terraform/github/actions.tf). For initial adoption, use
the current organization policies, variable values, visibility, and selected
repository IDs. Review variable values before committing them to this public
repository. Use `value` for a literal or `value_file` for a UTF-8 file relative
to `terraform/github`. Edit the release Maven settings, SSH configuration, and
known hosts directly in [variable-values](terraform/github/variable-values).

The token for this Terraform
root also needs the organization **Actions policies** and **Variables** permissions.
Pass the same credential to the REST provider with
`export TF_VAR_actions_token="$GITHUB_TOKEN"`. The REST provider manages the
two fork policies and Actions execution policy. The permissions API requires
the repository enablement mode on writes, so Terraform reads its current value
when planning. Re-plan if that mode changes before applying.

When switching away from selected actions, first run
`terraform state rm 'restful_resource.selected_actions[0]'` because GitHub
provides no DELETE endpoint for this organization setting.

## RunsOn Fleet (GitHub Actions runners)

[RunsOn Fleet](https://runs-on.com/) provides self-hosted GitHub Actions runners on AWS.
IBM and CommonHaus each deploy one independent stack with its own AWS credentials
and runner group. Both use the same GitHub App. The [shared module](terraform/modules/runs-on/main.tf)
configures the VPC, S3 gateway endpoint, secret lookups, runner group and RunsOn
deployment. Account directories own the backends, providers, regional family
lists and any account-specific setup such as IBM’s Uptycs packages.
Each stack launches runners on demand with no warm pool.

### Prerequisites

- [Terraform](https://www.terraform.io/) or [OpenTofu](https://opentofu.org/) installed
- AWS credentials with permissions to manage ECS, IAM, EC2, S3, Secrets Manager, and CloudWatch resources
- A [RunsOn license key](https://runs-on.com/docs/costs/licensing/)
- A GitHub App installed on the `hibernate` organization (see [fleet installation docs](https://runs-on.com/installation/fleet/))

Secrets (license key, GitHub App private key) are stored in AWS Secrets Manager
in each AWS account under `runs-on/license-key` and `runs-on/github-app-private-key` by default.
The `terraform.tfvars` files are checked into the repo and contain only non-secret values.

### GitHub token

Terraform needs a GitHub personal access token to create and manage runner groups.
Set it as `GITHUB_TOKEN` before running `terraform apply`.

**Fine-grained token** (recommended):

1. Go to GitHub → Settings → Developer settings → Personal access tokens → Fine-grained tokens
2. Set **Resource owner** to `hibernate`
3. Under **Organization permissions**, set **Self-hosted runners** to **Read and write**
4. No repository permissions are needed

**Classic token** (alternative):

1. Go to GitHub → Settings → Developer settings → Personal access tokens → Tokens (classic)
2. Select the **admin:org** scope ("Full control of orgs and teams, read and write org projects")

### Terraform state backend (one-time setup)

Terraform state is stored remotely in S3 so that multiple people can work on the same
configuration without conflicts. Each AWS account needs a state bucket
created once before the first `terraform init`.

For each account, run (with the appropriate AWS profile):

```shell
aws s3api create-bucket \
  --bucket hibernate-terraform-state-commonhaus \
  --region us-east-2 \
  --create-bucket-configuration LocationConstraint=us-east-2

aws s3api put-bucket-versioning \
  --bucket hibernate-terraform-state-commonhaus \
  --versioning-configuration Status=Enabled
```

Repeat for the IBM account with bucket `hibernate-terraform-state-ibm` in `us-east-1`
(omit `--create-bucket-configuration` for us-east-1).

Locking uses S3-native lock files (`use_lockfile = true`), so no DynamoDB table is needed.

### AWS credentials

Each stack targets a different AWS account. Set up a named profile for each.

**CommonHaus** — uses IAM Identity Center (SSO).
See [AWS Console - CommonHaus funded](https://github.com/commonhaus/project-hibernate/blob/main/wiki/resources.md#aws-console---commonhaus-funded)
for login details.

```shell
aws configure sso --profile commonhaus-hibernate
```

This walks you through selecting your SSO start URL, account, and role.
When prompted for the role, select `AWSAdministratorAccess`.

Then log in before running Terraform:

```shell
aws sso login --profile commonhaus-hibernate
export AWS_PROFILE=commonhaus-hibernate
```

**IBM** — uses browser-based login (requires AWS CLI v2.32+).
See [AWS Console - IBM/Harmony funded](https://github.com/commonhaus/project-hibernate/blob/main/wiki/resources.md#aws-console---ibmharmony-funded)
for login details.

```shell
aws login --profile ibm-hibernate
export AWS_PROFILE=ibm-hibernate
```

This opens your browser and authenticates with your console credentials.
The session lasts up to 12 hours. Your IAM identity must have the
`SignInLocalDevelopmentAccess` managed policy attached.

**Verify** your credentials are working:

```shell
aws sts get-caller-identity
```

### Usage

Run `terraform apply` in the IBM stack. If `terraform/runs-on-ibm/shared/`
contains at least one top-level `.deb`, supply the **complete package set**.
The apply uploads every supplied package, then removes any other `.deb` keys
from the shared artifacts bucket. Other file types in S3 are preserved. With
zero local packages (including a checkout containing only the tracked README
and .gitignore), the apply skips the package sync entirely.

The sync runs during apply using the AWS CLI and checks its caller ARN against
the Terraform provider. The parent plan shows the sync step. To preview which
packages would be removed, compare the local filenames with
`aws s3 ls s3://runs-on-ibm-hibernate-shared/ --recursive` using the IBM profile.

**Migrating from per-package state.** Switch to this revision for all future
applies. The old parent `terraform_data.upload_shared_deb` entries have no
destroy provisioner, so Terraform can remove those entries without deleting
objects. The first non-empty sync reads the live artifact bucket and reconciles
it directly, including packages from the old states. Supply all packages you
intend to keep before that apply. No state import, removal, or destroy command
is needed. The old `runs-on/packages/*.tfstate` files in
`hibernate-terraform-state-ibm` can stay archived. Running the previous
configuration against those states could recreate retired packages.

Roll out catalog changes one account at a time. [RunsOn v3.7.1](https://github.com/runs-on/terraform-aws-runs-on/blob/v3.7.1/modules/control_plane/control_plane_fleet/main.tf)
restarts the single Fleet controller when the catalog changes. New jobs on all
fleets in that account may queue during the restart. Jobs already running on
EC2 should continue. Verify that a new `linux-standard` job starts in the updated
account before applying the other stack or routing jobs to new fleets.

Set the AWS credentials for the target account, then run:

```shell
# CommonHaus stack (us-east-2)
cd terraform/runs-on-commonhaus
export AWS_PROFILE=commonhaus-hibernate
export GITHUB_TOKEN="ghp_..."
terraform init
terraform plan
terraform apply
```

```shell
# IBM stack (us-east-1)
cd terraform/runs-on-ibm
export AWS_PROFILE=ibm-hibernate
export GITHUB_TOKEN="ghp_..."
terraform init
terraform plan
terraform apply
```

### Verification after apply

After `terraform apply` succeeds, verify the deployment:

1. **Check the runner group exists on GitHub**:
   go to https://github.com/organizations/hibernate/settings/actions/runner-groups
   and confirm `runs-on-commonhaus-hibernate` (or `runs-on-ibm-hibernate`) appears.

2. **Check the ECS service is running in AWS**:
   ```shell
   aws ecs list-clusters
   aws ecs list-services --cluster runs-on-commonhaus-hibernate
   ```

3. **Check CloudWatch logs for the control plane**:
   ```shell
   aws logs describe-log-groups --log-group-name-prefix runs-on
   ```

4. **Run a test workflow on each fleet** to confirm runners register and pick up jobs
   (see "Workflow usage" below). If the job stays queued, check that the
   workflow's `runs-on` label matches the fleet name exactly, and that the
   repository is visible to the runner group.

### Troubleshooting queued jobs

When GitHub Actions jobs stay queued instead of starting, check the fleet's
CloudWatch logs in the fleet's region (`us-east-2` for CommonHaus, `us-east-1`
for IBM). Filter for `Fleet capacity plan evaluated` and
`Completed fleet launch batch` events. The key fields to look at:

| Symptom | Where to look | Likely cause |
|---|---|---|
| `launch_backoff=true`, `planned_launch_count=0` | `Fleet capacity plan evaluated` log | A previous launch got zero fulfillment from EC2; the fleet is waiting before retrying. Check the preceding `Completed fleet launch batch` for the root cause. |
| `fleet_unfulfilled_count` > 0 in launch batch | `Completed fleet launch batch` log | EC2 could not place instances. Usually Spot capacity exhaustion in the configured families, or a vCPU quota cap (see below). |
| Spot vCPU quota at 100% on the [Service Quotas console](https://console.aws.amazon.com/servicequotas/home/services/ec2/quotas/) | Search for **"All Standard (A, C, D, H, I, M, R, T, Z) Spot Instance Requests"** | The account's Spot vCPU limit is too low. Request an increase (self-service, usually instant). 128 vCPUs (up to 32 concurrent 4-vCPU runners) is a reasonable starting point. |
| Quota _not_ hit, but launches still unfulfilled | Spot Advisor or `spot-advisor-data.json` | Spot capacity exhausted for the configured instance families. Widen the `family` list with low-interruption alternatives (see "Choosing instance families" below). |
| `RequestLimitExceeded` in logs | CloudWatch logs | EC2 API rate limit hit. Check the rate-limiter gauges on the CloudWatch dashboard. If RunsOn's internal pacing is the bottleneck, raise `app_size`; if AWS itself is throttling, request higher EC2 API rate limits via an [AWS Support case](https://docs.aws.amazon.com/AWSEC2/latest/APIReference/throttling.html#throttling-increase). |
| Jobs running on-demand unexpectedly | SNS alerts, CloudWatch logs | Spot circuit breaker tripped after repeated interruptions, or `MaxSpotInstanceCountExceeded`. Check and raise the Spot vCPU quota. |

Two OpenTelemetry metrics help isolate the bottleneck (visible on the
CloudWatch dashboard created by the RunsOn stack — find it under
**CloudWatch > Dashboards** and search for the stack name, e.g.
`runs-on-commonhaus-hibernate`):

- **`runs_on_internal_queue_duration_seconds`** — time until RunsOn starts
  placing the job. This is the part `app_size` controls (worker concurrency).
- **`runs_on_overall_queue_duration_seconds`** — time until the job actually
  runs (includes EC2 launch, boot, runner registration).

If overall duration rises while internal duration stays flat, the bottleneck is
EC2 capacity or boot/registration — not worker concurrency.

### Workflow usage

Choose a fleet and set `env` to `commonhaus` or `ibm`. All runners are x64 with
80 GB root volumes. `linux-slim` and `linux-small` use `price-capacity-optimized`
Spot allocation. `linux-standard` and `linux-large` use `capacity-optimized`.
All four fleets allow on-demand fallback.

| Fleet | vCPUs | RAM | Ubuntu 24.04 image | Workload |
| --- | --- | --- | --- | --- |
| `linux-slim` | 2 | 4–8 GB | Minimal | Short automation jobs that need little tooling |
| `linux-small` | 2–4 | 8–16 GB | Full | Cost-sensitive Maven or Gradle builds with light testing |
| `linux-standard` | 4–8 | 16–32 GB | Full | General CI with at least the [public ubuntu-latest hardware specs](https://docs.github.com/en/actions/reference/runners/github-hosted-runners) |
| `linux-large` | 8 | 16–32 GB | Full | CPU-intensive or timeout-sensitive tests on seventh-generation or newer instances |

The [minimal image](https://runs-on.com/docs/runners/platforms/linux/) includes Git,
Docker and Python, but lacks Java and the AWS CLI. Set `timeout-minutes: 15` in
short jobs to match GitHub's slim time limit. IBM's preinstall script downloads a
temporary AWS CLI when needed to install Uptycs, adding some startup time.

Instance performance varies even within `linux-large`. Use dedicated infrastructure
for benchmarks. To move Spanner PostgreSQL tests after deployment, set the
[`RUNNER_DB_SPANNERPGSQL` property](https://github.com/hibernate/.github/blob/main/CI_RUNNERS.md)
to `runs-on/fleet=linux-large/env=commonhaus`. The existing standard label stays valid.

```yaml
jobs:
  build:
    runs-on: runs-on/fleet=linux-standard/env=commonhaus
    # or: runs-on/fleet=linux-standard/env=ibm
    steps:
      - uses: runs-on/action@v2
      - uses: actions/checkout@v7
      - run: echo "Hello from RunsOn Fleet"
```

### Choosing instance families

Set each fleet's `families` in the regional module call for
[IBM](terraform/runs-on-ibm/main.tf) or [CommonHaus](terraform/runs-on-commonhaus/main.tf).
The [shared catalog](terraform/modules/runs-on/catalog.tf) defines hardware ranges,
images and allocation strategies. Validate both stacks after changing shared settings.

1. **Eligible sizes** — a single CPU or RAM value is exact. A pair gives an inclusive
   range. For example, standard accepts `m*.xlarge` (4 vCPU, 16 GB), `r*.xlarge`
   (4 vCPU, 32 GB) and `c*.2xlarge` (8 vCPU, 16 GB). Small and standard overlap
   at 4 vCPU and 16 GB. Enter exact family names such as `m8i` and
   `m8id`. The catalog appends `.*` to avoid [RunsOn prefix matching](https://runs-on.com/docs/runners/labels/)
   that would also include Flex variants. Keep older pools such as `m5a`
   available to standard while excluding them from large due to observed
   Spanner PostgreSQL timeouts.

2. **Spot interruption rate** — check the
   [AWS Spot Instance Advisor](https://aws.amazon.com/ec2/spot/instance-advisor/)
   or its underlying data at
   `https://spot-bid-advisor.s3.amazonaws.com/spot-advisor-data.json`
   (field `r` maps to ranges: 0 = <5%, 1 = 5–10%, 2 = 10–15%, 3 = 15–20%,
   4 = >20%). Prefer families at ≤10% in the fleet's region. Drop families
   that climb above 15–20%.

3. **Availability** — check the dataset timestamp and each eligible size in both
   regions (IBM in us-east-1, CommonHaus in us-east-2). Interruption rates are
   historical. Check queue times, unfulfilled launches and on-demand fallback
   in the affected region before narrowing a fleet’s list.

## Ansible

The `ansible/` directory contains an Ansible playbook to set up the Hibernate infrastructure.

The Ansible playbook does not make extensive usage of variables as we don't expect to need that: feel free to take inspiration from these but don't expect this to be a general purpose framework to set up a CI environment.

We prefer to make some assumptions and keep this simple;
among others, we expect to run CI machines on Fedora and the website on Amazon Linux.

The website node runs on AWS Lightsail (Amazon Linux).
The Jenkins coordinator node runs on a permanent EC2 instance,
while most Jenkins worker nodes run on AWS EC2 instances launched by the Jenkins AWS EC2 plugin,
and some Jenkins worker nodes are managed by partners.

### Running ansible

#### Set up the environment

Before doing anything, install Ansible, then the required collections:

	cd ansible
	ansible-galaxy collection install -r requirements.yml

#### Update the inventory file (server addresses and keys)

You will need to update the inventory file `ansible/hosts` to point to the servers you just launched.
Gather the public IP address or public DNS for each server,
and paste it in the 'hosts' file in the appropriate section:

- The address of the Lightsail website instance in `websites`
- The address of the AWS Jenkins CI coordinator node in `jenkins-coordinator`
- The address of the AWS Jenkins CI worker node in `jenkins-worker`

Make sure to update the paths to the private keys as necessary.

Do not commit these changes unless your changes may be useful to other users.

#### Run playbooks

> [!WARNING]
> Do not try executing this without knowing what you're doing -- see the "Setup of new nodes" and "Maintenance of existing nodes" sections.  

You can run the Ansible playbook like this:

	cd ansible
	ansible-playbook -i hosts site.yml

You can also run the playbook on a subset of the hosts in the file using the parameter "--limit":

    ansible-playbook -i hosts site.yml --limit jenkins-worker

If you want to have the list of IP affected without running the playbook you can use the option "--list-hosts":

    ansible-playbook -i hosts site.yml --limit jenkins-worker --list-hosts

It is also possible to execute specific tasks using tags:

    ansible-playbook -i hosts site.yml --limit jenkins-worker --tags "generate-script"

More details about tags can be found the ansible documentation.

#### Performance Tip

When only updating the worker nodes (which run on Fedora), it is recommended to enable SSH pipelining which will make things go quite a bit faster. To do so, specify pipelining = True in ansible.cfg. (This couldn't work on RHEL 7 for security reasons, it might work on RHEL 8)

### Setup of new nodes

#### Preparations: SSH keys

##### Lightsail (website node)

Lightsail does not support cloud-init user data scripts.
When creating a Lightsail instance, select an SSH key pair in the Lightsail console
(this provides initial access for one admin to run Ansible).
The Ansible playbook then deploys all admin SSH keys from
`ansible/roles/websites/files/ec2-user-authorized_keys` to the instance.
To grant additional users SSH access, add their public keys to that file
and re-run the Ansible playbook.

##### EC2 (CI nodes)

If your SSH key was never used to build the CI servers,
you will need to add the public key to the `cloud-init` file at the root of this git repository.
Then update the following launch templates owned by the `hibernate` organization on AWS accordingly,
by setting the "user data" to the content of the `cloud-init` file:

 - `jenkins-ci-coordinator`
 - `jenkins-ci-worker-ami-building`

You can use a different organization and launch templates of course, but we won't pay your AWS bills.

#### Boot the servers

You should run:
- 1 Amazon Linux instance on Lightsail to host the websites:
  - Create an Amazon Linux instance in the Lightsail console.
  - Attach a static IP in the Lightsail networking tab.
  - Open ports 80 and 443 in the Lightsail firewall.
  - Open port 22 for SSH (restrict to your IP range if possible).
- 1 Fedora instance to host the Jenkins coordinator:
  - Start it on AWS EC2 and use the `jenkins-ci-coordinator` launch template.
  - Don't forget to assign the `JenkinsCICoordinator` IAM Role to the new EC2 instance.
- 1 Fedora instance to create an AMI for the various Jenkins worker nodes,
  which will then be used by the Jenkins AWS EC2 plugin to spawn workers on demand.
  - Start it on AWS EC2 and use the `jenkins-ci-worker-ami-building` launch template.
  - Note worker node instances are expected to provide an "instance storage" volume
    that the node will mount as `/mnt/workdir` and use for docker and jenkins data.
    Failing that, you're likely to see errors in your builds, e.g. "no space left on device".

Boot EC2 instances using the provided `cloud-init` script.
When booting machines from the UI, you can paste the content of `cloud-init` into the "Customisation Script" section on the AWS console.

#### Specifics of each node

##### Websites (Lightsail)

You'll likely want to restore from a previous instance.
This involves multiple steps, ansible is just one part of it.

- Run the Ansible playbook (will fail in the Certbot step) -- see "Running ansible" above
- SSH into the new instance with agent forwarding: `ssh -A ec2-user@<new-instance-ip>`
- Sync with the previous instance using:
  ```
  sudo --preserve-env=SSH_AUTH_SOCK rsync -avz --rsync-path="sudo rsync" --mkpath --delete --progress --verbose -e "ssh" <old-instance-host>:/etc/letsencrypt/ /etc/letsencrypt/
  sudo --preserve-env=SSH_AUTH_SOCK rsync -avz --rsync-path="sudo rsync" --mkpath --delete --progress --verbose -e "ssh" <old-instance-host>:/var/www/ /var/www/
  ```
- Point the Lightsail static IP (or update DNS) to the new instance
- Run the Ansible playbook again (for certbot)

##### Jenkins coordinator

You'll likely want to restore from a previous instance.
This involves multiple steps, ansible is just one part of it.

- Run the Ansible playbook (will fail in the Certbot step) -- see "Running ansible" above
- Sync with the previous instance using:
  ```
  sudo rsync -avz --rsync-path="sudo rsync" --mkpath --delete --progress --verbose -e "ssh -i /home/fedora/.ssh/id_ed25519" fedora@172.30.1.79:/home/jenkins/ /home/jenkins/
  sudo rsync -avz --rsync-path="sudo rsync" --mkpath --delete --progress --verbose -e "ssh -i /home/fedora/.ssh/id_ed25519" fedora@172.30.1.79:/var/lib/jenkins/ /var/lib/jenkins/
  sudo rsync -avz --rsync-path="sudo rsync" --mkpath --delete --progress --verbose -e "ssh -i /home/fedora/.ssh/id_ed25519" fedora@172.30.1.79:/etc/letsencrypt/ /etc/letsencrypt/
  ```
- On old and new, run ` sudo systemctl stop jenkins`
- Sync with the previous instance using:
  ```
  sudo rsync -avz --rsync-path="sudo rsync" --mkpath --delete --progress --verbose -e "ssh -i /home/fedora/.ssh/id_ed25519" fedora@172.30.1.79:/var/lib/jenkins/ /var/lib/jenkins/
  ```
- Switchover the elastic IP
- Run `sudo systemctl start jenkins`
- Run the Ansible playbook again (for certbot)

##### Jenkins worker nodes

- Run the Ansible playbook (will fail in the Certbot step) -- see "Running ansible" above
- Create an image from the `Instances` panel of the AWS EC2 console:
  select the instance, then click `Actions > Image > Create Image`.
- Do not forget to update the AMI in the Jenkins AWS EC2 plugin "Cloud" configuration.

### Maintenance of existing nodes

#### Updating the website and CI coordinator nodes

Ansible should run a `dnf update` automatically, so just do this:

```shell
cd ansible
ansible-playbook -i hosts site.yml --limit jenkins-coordinator
```

or:

```shell
cd ansible
ansible-playbook -i hosts site.yml --limit websites
```

Initially, you might want to run the following command to inject the Uptycs configuration:

```shell
cd ansible
ansible-playbook -i hosts site.yml --limit jenkins-coordinator --extra-vars "owner_tags='OWNER/IBM_TALENT_ID1,OWNER/IBM_TALENT_ID2'"
```

#### Making changes to the Jenkins worker nodes

The Ansible playbook is designed so it can be re-run on your existing infrastructure without undoing configuration you did on the previous step.

To make changes to the configuration of a Jenkins worker node:

1. Update the playbook.
2. Start an instance on AWS (see first setup) using the current Jenkins worker node AMI. Alternatively, you can start from a fresh AMI.
3. Run the ansible-playbook command again (see first setup).
4. If it doesn't work, iterate.
5. When it works, commit and push the changes so that next time we'll need to rebuild nodes they will include your changes.
