# Fase 4: dos repositorios con escaneo de vulnerabilidades al subir
resource "aws_ecr_repository" "app" {
  for_each = toset(["andes-frontend", "andes-api"])

  name                 = each.key
  image_tag_mutability = "MUTABLE"
  force_delete         = true # permite destruir aunque haya imagenes

  image_scanning_configuration {
    scan_on_push = true
  }
}
