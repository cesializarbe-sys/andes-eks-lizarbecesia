# Alerta de presupuesto de 10 USD. Se aplica UNA vez y no se destruye junto con el cluster.
terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

variable "email" {
  description = "Correo que recibe la alerta"
  type        = string
}

variable "alumno" {
  description = "apellido-nombre"
  type        = string
}

resource "aws_budgets_budget" "ap7" {
  name         = "andes-ap7-10usd"
  budget_type  = "COST"
  limit_amount = "10"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  # Sin esto los creditos dejan el gasto en 0 y la alerta nunca se dispara
  cost_types {
    include_credit = false
    include_refund = false
  }

  dynamic "notification" {
    for_each = [50, 100]
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "PERCENTAGE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.email]
    }
  }

  tags = {
    Proyecto = "AP7"
    Alumno   = var.alumno
  }
}
