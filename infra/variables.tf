variable "region" {
  description = "Region de AWS"
  type        = string
  default     = "us-east-1"
}

variable "apellido" {
  description = "Apellido en minusculas; forma el nombre del cluster andes-eks-<apellido>"
  type        = string
  default     = "lizarbe"
}

variable "alumno" {
  description = "Valor de la etiqueta Alumno, con formato apellido-nombre"
  type        = string

  validation {
    condition     = can(regex("^[a-z]+(-[a-z]+)+$", var.alumno)) && !endswith(var.alumno, "-tunombre")
    error_message = "Escribe tu valor real con formato apellido-nombre, en minusculas y sin tildes."
  }
}

variable "kubernetes_version" {
  description = "Version de Kubernetes en soporte estandar de EKS"
  type        = string
  default     = "1.36"
}

variable "vpc_cidr" {
  description = "Bloque CIDR de la VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "azs" {
  description = "Dos zonas de disponibilidad"
  type        = list(string)
  default     = ["us-east-1a", "us-east-1b"]
}

variable "public_subnets" {
  type    = list(string)
  default = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnets" {
  type    = list(string)
  default = ["10.0.11.0/24", "10.0.12.0/24"]
}

variable "instance_type" {
  description = "Tipo de nodo elegible en el plan gratuito"
  type        = string
  default     = "c7i-flex.large"

  validation {
    condition     = contains(["c7i-flex.large", "t3.small"], var.instance_type)
    error_message = "La consigna solo permite c7i-flex.large o t3.small."
  }
}

variable "node_min" {
  type    = number
  default = 1
}

variable "node_max" {
  type    = number
  default = 3
}

variable "node_desired" {
  type    = number
  default = 2
}

variable "namespace" {
  description = "Namespace de la aplicacion"
  type        = string
  default     = "andes-prod"
}

variable "github_owner" {
  description = "Usuario u organizacion de GitHub"
  type        = string
}

variable "github_repo" {
  description = "Nombre del repositorio"
  type        = string
  default     = "andes-eks-lizarbe"
}

variable "github_owner_id" {
  description = "ID numerico del propietario (gh api users/<owner> --jq .id)"
  type        = string
}

variable "github_repo_id" {
  description = "ID numerico del repositorio (gh api repos/<owner>/<repo> --jq .id)"
  type        = string
}

variable "create_github_oidc_provider" {
  description = "false si la cuenta ya tiene el proveedor OIDC de GitHub"
  type        = bool
  default     = true
}
