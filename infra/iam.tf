# IAM con minimo privilegio mediante EKS Pod Identity: un rol por componente

data "aws_iam_policy_document" "pod_identity_trust" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

# Politica oficial del AWS Load Balancer Controller v3.7.0
resource "aws_iam_policy" "lb_controller" {
  name   = "${local.cluster_name}-lbc"
  policy = file("${path.module}/policies/aws-load-balancer-controller.json")
}

locals {
  pod_identity_roles = {
    "lbc"        = aws_iam_policy.lb_controller.arn
    "ebs-csi"    = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
    "cloudwatch" = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
  }
}

resource "aws_iam_role" "pod_identity" {
  for_each = toset(["lbc", "ebs-csi", "cloudwatch"])

  name               = "${local.cluster_name}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json
}

resource "aws_iam_role_policy_attachment" "pod_identity" {
  for_each = toset(["lbc", "ebs-csi", "cloudwatch"])

  role       = aws_iam_role.pod_identity[each.key].name
  policy_arn = local.pod_identity_roles[each.key]
}

# Las asociaciones de EBS CSI y CloudWatch se declaran en sus add-ons (eks.tf).
# El Load Balancer Controller se instala con Helm, por eso su asociacion va aqui.
resource "aws_eks_pod_identity_association" "lb_controller" {
  cluster_name    = module.eks.cluster_name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.pod_identity["lbc"].arn
}
