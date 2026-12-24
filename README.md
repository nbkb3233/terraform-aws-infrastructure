# Terraform AWS Three-Tier Infrastructure

A personal infrastructure demo with a two-AZ public ALB tier, private EC2 Auto Scaling application tier, and isolated PostgreSQL RDS tier.

This is a personal learning/demo project, not an implementation from a previous employer. It is designed to be reviewed, run, and extended independently.

## Architecture and how it works

An ALB sends HTTP traffic to private NGINX instances across two AZs. Per-AZ NAT provides outbound package access; the app tier scales on CPU. Separate database subnets have no internet route, and security-group rules restrict inbound traffic. AWS manages the RDS master password.

## Quick start

Requires Terraform 1.6+, AWS credentials with appropriate permissions, and a disposable AWS account or sandbox.

**Billable lab:** ALB, two NAT gateways, EC2, RDS, storage and secrets can incur costs. Review the plan first and destroy promptly.

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit allowed_cidr to your own trusted IPv4 CIDR.
terraform init
terraform fmt
terraform validate
terraform plan -out=demo.tfplan
# Only in an approved sandbox:
terraform apply demo.tfplan
terraform output demo_url
terraform destroy
rm -f demo.tfplan
```

## Troubleshooting and limitations

If targets remain unhealthy, inspect target health, ASG activity, route tables and instance bootstrap. This is a topology demonstration: the static web page does not query PostgreSQL. RDS Multi-AZ is optional and off by default; the application tier is designed for multi-AZ operation. Production would need HTTPS, controlled access/SSM, remote encrypted state with locking, backup retention, database access for application identities, monitoring, and review of outbound bootstrap access. No live AWS deployment was performed.

## Interview discussion

Explain what you validated, what you changed, how you would diagnose a failure, and what additional controls would be required before a production rollout. Never claim a production deployment based on this demo alone.
