provider "aws" {
  region = "us-east-1"
}

resource "aws_security_group" "mi-sg-ec2" {
  name        = "mi-sg-ec2"
  description = "Mi grupo de seguridad de EC2"
  vpc_id      = "vpc-064a64c0d4d0c1a8f"
}

resource "aws_security_group" "mi-sg-elb" {
  name        = "mi-sg-elb"
  description = "Mi grupo de seguridad de ELB"
  vpc_id      = "vpc-064a64c0d4d0c1a8f"
}

// EC2
// reglas de entrada del EC2
resource "aws_vpc_security_group_ingress_rule" "ingress-http-ec2" {
  security_group_id            = aws_security_group.mi-sg-ec2.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.mi-sg-elb.id
}

// regla de salida del EC2
resource "aws_vpc_security_group_egress_rule" "egress-internet-ec2" {
  security_group_id = aws_security_group.mi-sg-ec2.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

// ELB
resource "aws_vpc_security_group_ingress_rule" "ingress-http-elb" {
  security_group_id = aws_security_group.mi-sg-elb.id
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "egress-http-elb" {
  security_group_id            = aws_security_group.mi-sg-elb.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
  referenced_security_group_id = aws_security_group.mi-sg-ec2.id
}

resource "aws_instance" "mi-instancia-ec2" {
  ami                    = "ami-00be561c77abfcb70"
  instance_type          = "t3.micro"
  key_name               = "mi-primera-llaves-cl"
  count                  = 3
  vpc_security_group_ids = [aws_security_group.mi-sg-ec2.id]
  user_data              = <<-USERDATA
  #!/bin/bash

  dnf update -y

  dnf install -y httpd git

  git clone https://github.com/edison-89/app-web-cloud.git /tmp/aplicacion

  rm -rf /var/www/html/*
  cp -r /tmp/aplicacion/* /var/www/html/

  sed -i "s|\HOSTNAME|$(hostname)|g" /var/www/html/index.html

  systemctl enable --now httpd

  USERDATA
  tags = {
    Name = "mi-instancia-ec2-${count.index + 1}"
  }
}

resource "aws_alb" "mi-alb" {
  name               = "mi-alb"
  internal           = false
  load_balancer_type = "application"
  ip_address_type    = "ipv4"
  security_groups    = [aws_security_group.mi-sg-elb.id]
  subnets            = ["subnet-07f65fa85c395b5d7", "subnet-0d35e1e067f891454", "subnet-0f45ff5419d96c98b", "subnet-077502e4c2e013777", "subnet-0535dc2d0ac6ca4c9", "subnet-03406ca3c0484b56d"]
  tags = {
    Name = "mi-alb"
  }

}

resource "aws_alb_target_group" "mi-target-group" {
  name                          = "mi-target-group"
  port                          = 80
  protocol                      = "HTTP"
  protocol_version              = "HTTP1"
  target_type                   = "instance"
  vpc_id                        = "vpc-064a64c0d4d0c1a8f"
  load_balancing_algorithm_type = "round_robin"
  health_check {
    enabled             = true
    port                = 80
    path                = "/"
    protocol            = "HTTP"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 2
    matcher             = "200"
  }
  tags = {
    Name = "mi-target-group"
  }
}

resource "aws_alb_target_group_attachment" "mi-target-group-attachment" {
  count            = 3
  target_group_arn = aws_alb_target_group.mi-target-group.arn
  target_id        = aws_instance.mi-instancia-ec2[count.index].id
  port             = 80
}


resource "aws_alb_listener" "mi-listener" {
  load_balancer_arn = aws_alb.mi-alb.arn
  port              = 80
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_alb_target_group.mi-target-group.arn
  }
}
