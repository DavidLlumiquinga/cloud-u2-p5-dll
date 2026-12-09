provider "aws" {
  region = var.region
  
}

resource "aws_security_group" "mi-sg-ec2" {
    name        = "mi-sg-ec2"
    description = "Security Group para las instancias EC2"
    vpc_id      = "vpc-09b14f4b1df091d8b"
}

resource "aws_security_group" "mi-sg-elb" {
    name        = "mi-sg-elb"
    description = "Security Group para el Application Load Balancer"
    vpc_id      = "vpc-09b14f4b1df091d8b"
}

//reglas entrada SG EC2

resource "aws_vpc_security_group_ingress_rule" "http_ingress_ec2" {
    security_group_id= aws_security_group.mi-sg-ec2.id
    referenced_security_group_id=aws_security_group.mi-sg-elb.id
    ip_protocol="tcp"
    from_port=80
    to_port=80
}

//regla de entra SSH opcional

//reglas de salida SG EC2
//regla de internet

resource "aws_vpc_security_group_egress_rule" "internet_egress_ec2" {
    security_group_id = aws_security_group.mi-sg-ec2.id
    ip_protocol="-1"
    cidr_ipv4="0.0.0.0/0"
}

//reglas de entrada SG ELB

//reglas de entrada HTTP
 resource "aws_vpc_security_group_ingress_rule" "http_ingress_elb" {
    security_group_id = aws_security_group.mi-sg-elb.id
    ip_protocol = "tcp"
    from_port =80
    to_port = 80
    cidr_ipv4 = "0.0.0.0/0"
 }

 //reglas de salida SG ELB
// regla de salida a HTTP
 resource "aws_vpc_security_group_egress_rule" "http_egress_elb" {
    security_group_id =aws_security_group.mi-sg-elb.id
    referenced_security_group_id= aws_security_group.mi-sg-ec2.id
    ip_protocol="tcp"
    from_port=80
    to_port=80
 }

 //creacion de las 3 instancias EC2

resource "aws_instance" "mi-instancia-ec2" {
    count = 3
    ami = "ami-0f79cf3a8ae221a95"
    instance_type = "t2.micro"
    key_name = "mi-par-claves-elb"
    vpc_security_group_ids = [aws_security_group.mi-sg-ec2.id]

    user_data = <<-EOF
#!/bin/bash

dnf update -y
dnf install -y httpd
systemctl enable --now httpd

# Declarar las variables
IP=$(hostname -I)
USUARIO=$(whoami)
HOSTNAME=$(hostname)
FECHA=$(date)

# Pagina HTML
cat > /var/www/html/index.html <<EOF
<!DOCTYPE html>
<html lang="es">
<head>
<meta charset="UTF-8">
<title>Mi primera instancia EC2</title>
</head>
<body>
<h1>Bienvenidos a AWS</h1>
<h1>IP: $IP</h1>
<h1>Usuario: $USUARIO</h1>
<h1>Hostname: $HOSTNAME</h1>
<h1>Fecha: $FECHA</h1>
</body>
</html>
EOF

    tags = {
        Name = "mi-instancia-ec2-${count.index + 1}"
    }
}

//Crear el ALB

resource "aws_lb" "mi-alb"{
    name= "mi-alb-terraform"
    //false: balanceador publico, true: balanceador privado
    internal = false
    load_balancer_type= "application"
    ip_address_type ="ipv4"
    security_groups = [aws_security_group.mi-sg-elb.id]
    subnets= ["subnet-0bade8850f7491fcc","subnet-0aab8f6751d302d5f", "subnet-0df7aab0d01bf0940", "subnet-08ac085b5dd059b50", "subnet-091720edf83f7669c", "subnet-0cfe58facb6a809c6"]
    tags = {
        Name = "mi-alb-terraform"
    }
}


//crear el target group

resource "aws_lb_target_group" "mi-target-group" {
    name = "mi-target-group-terraform"
    port = 80 //protocolo con el que se comunicara con las instancias
    protocol ="HTTP"
    protocol_version = "HTTP1"
    target_type = "instance" //tipo de targe, puede ser instance ip o lambda
    //VPC donde se encuentra las instancia EC2
    vpc_id="vpc-09b14f4b1df091d8b"
    load_balancing_algorithm_type ="round_robin"

    //health check
    health_check {
        //habilitar health check
        enabled = true
        //protocolo de health check
        protocol = "HTTP"
        port = "80"
        path = "/"
        interval = 30
        timeout = 5
        healthy_threshold = 2
        unhealthy_threshold = 2//numero de respuesta fallida para considerar la instancia no saludable
        matcher="200"
    }
    tags = {
        Name = "mi-target-group-terraform" 
    }
}


//asociar el target group con las instancias EC2
resource "aws_lb_target_group_attachment" "mi-target-group-attachment" {
    count = 3
    target_group_arn = aws_lb_target_group.mi-target-group.arn  //identificador del target group 
    target_id = aws_instance.mi-instancia-ec2[count.index].id  //identificador de la instancia EC2 que se asociara al target group
    port = 80  //el puerto con el que se comunicara con la instancia EC2, el mismo que el puerto del target group
}

//crear el listener del ALB
resource "aws_lb_listener" "mi-listener" {
    load_balancer_arn = aws_lb.mi-alb.arn  //identificador del ALB a asociar el listener
    port = 80  //puerto de escucha del listener
    protocol = "HTTP"  
    default_action {
        type = "forward"
        target_group_arn = aws_lb_target_group.mi-target-group.arn
    }
}
