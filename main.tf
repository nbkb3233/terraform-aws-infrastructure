data "aws_availability_zones" "available" {
  state = "available"
}
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}
locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}
resource "aws_vpc" "demo" {
  cidr_block = "10.40.0.0/16"
  enable_dns_support = true
  enable_dns_hostnames = true
}
resource "aws_internet_gateway" "demo" {
  vpc_id = aws_vpc.demo.id
}
resource "aws_subnet" "public" {
  count = 2
  vpc_id = aws_vpc.demo.id
  availability_zone = local.azs[count.index]
  cidr_block = cidrsubnet(aws_vpc.demo.cidr_block, 8, count.index)
}
resource "aws_subnet" "app" {
  count = 2
  vpc_id = aws_vpc.demo.id
  availability_zone = local.azs[count.index]
  cidr_block = cidrsubnet(aws_vpc.demo.cidr_block, 8, count.index + 10)
}
resource "aws_subnet" "db" {
  count = 2
  vpc_id = aws_vpc.demo.id
  availability_zone = local.azs[count.index]
  cidr_block = cidrsubnet(aws_vpc.demo.cidr_block, 8, count.index + 20)
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.demo.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.demo.id
  }
}
resource "aws_route_table_association" "public" {
  count = 2
  subnet_id = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}
resource "aws_eip" "nat" {
  count = 2
  domain = "vpc"
}
resource "aws_nat_gateway" "app" {
  count = 2
  allocation_id = aws_eip.nat[count.index].id
  subnet_id = aws_subnet.public[count.index].id
  depends_on = [aws_internet_gateway.demo, aws_route_table_association.public]
}
resource "aws_route_table" "app" {
  count = 2
  vpc_id = aws_vpc.demo.id
  route {
    cidr_block = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.app[count.index].id
  }
}
resource "aws_route_table_association" "app" {
  count = 2
  subnet_id = aws_subnet.app[count.index].id
  route_table_id = aws_route_table.app[count.index].id
}
resource "aws_route_table" "db" {
  vpc_id = aws_vpc.demo.id
}
resource "aws_route_table_association" "db" {
  count = 2
  subnet_id = aws_subnet.db[count.index].id
  route_table_id = aws_route_table.db.id
}
resource "aws_security_group" "alb" {
  name_prefix = "demo-alb-"
  vpc_id = aws_vpc.demo.id
}
resource "aws_security_group" "app" {
  name_prefix = "demo-app-"
  vpc_id = aws_vpc.demo.id
}
resource "aws_security_group" "db" {
  name_prefix = "demo-db-"
  vpc_id = aws_vpc.demo.id
}
resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  cidr_ipv4 = var.allowed_cidr
  ip_protocol = "tcp"
  from_port = 80
  to_port = 80
}
resource "aws_vpc_security_group_egress_rule" "alb_to_app" {
  security_group_id = aws_security_group.alb.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol = "tcp"
  from_port = 80
  to_port = 80
}
resource "aws_vpc_security_group_ingress_rule" "app_http" {
  security_group_id = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.alb.id
  ip_protocol = "tcp"
  from_port = 80
  to_port = 80
}
resource "aws_vpc_security_group_egress_rule" "app_https" {
  security_group_id = aws_security_group.app.id
  cidr_ipv4 = "0.0.0.0/0"
  ip_protocol = "tcp"
  from_port = 443
  to_port = 443
}
resource "aws_vpc_security_group_egress_rule" "app_to_db" {
  security_group_id = aws_security_group.app.id
  referenced_security_group_id = aws_security_group.db.id
  ip_protocol = "tcp"
  from_port = 5432
  to_port = 5432
}
resource "aws_vpc_security_group_ingress_rule" "db_postgres" {
  security_group_id = aws_security_group.db.id
  referenced_security_group_id = aws_security_group.app.id
  ip_protocol = "tcp"
  from_port = 5432
  to_port = 5432
}
resource "aws_lb" "demo" {
  name = "personal-demo-alb"
  internal = false
  load_balancer_type = "application"
  subnets = aws_subnet.public[*].id
  security_groups = [aws_security_group.alb.id]
}
resource "aws_lb_target_group" "demo" {
  name = "personal-demo-web"
  port = 80
  protocol = "HTTP"
  vpc_id = aws_vpc.demo.id
  health_check {
    path = "/"
    matcher = "200"
  }
}
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.demo.arn
  port = 80
  protocol = "HTTP"
  default_action {
    type = "forward"
    target_group_arn = aws_lb_target_group.demo.arn
  }
}
resource "aws_launch_template" "demo" {
  name_prefix = "personal-demo-"
  image_id = data.aws_ssm_parameter.al2023.value
  instance_type = "t3.micro"
  vpc_security_group_ids = [aws_security_group.app.id]
  metadata_options {
    http_tokens = "required"
  }
  user_data = base64encode(<<-EOF
    #!/bin/bash
    set -eux
    dnf -y install nginx
    echo "Personal Terraform infrastructure demo" > /usr/share/nginx/html/index.html
    systemctl enable --now nginx
  EOF
  )
}
resource "aws_autoscaling_group" "demo" {
  min_size = 2
  max_size = 4
  desired_capacity = 2
  vpc_zone_identifier = aws_subnet.app[*].id
  target_group_arns = [aws_lb_target_group.demo.arn]
  health_check_type = "ELB"
  health_check_grace_period = 300
  launch_template {
    id = aws_launch_template.demo.id
    version = "$Latest"
  }
  depends_on = [aws_route_table_association.app, aws_lb_listener.http]
}
resource "aws_autoscaling_policy" "cpu" {
  name = "demo-cpu-target"
  autoscaling_group_name = aws_autoscaling_group.demo.name
  policy_type = "TargetTrackingScaling"
  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 50
  }
}
resource "aws_db_subnet_group" "demo" {
  name = "personal-demo-db"
  subnet_ids = aws_subnet.db[*].id
}
resource "aws_db_instance" "demo" {
  identifier = "personal-demo-postgres"
  engine = "postgres"
  instance_class = "db.t3.micro"
  allocated_storage = 20
  storage_encrypted = true
  username = "demo_admin"
  manage_master_user_password = true
  db_subnet_group_name = aws_db_subnet_group.demo.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible = false
  multi_az = var.database_multi_az
  backup_retention_period = 1
  skip_final_snapshot = true
}
