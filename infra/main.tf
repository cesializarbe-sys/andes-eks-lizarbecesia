locals {
  cluster_name = "andes-eks-${var.apellido}"

  tags = {
    Proyecto = "AP7"
    Alumno   = var.alumno
  }
}
