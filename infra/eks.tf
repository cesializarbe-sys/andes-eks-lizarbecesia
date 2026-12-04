# Fase 2: cluster EKS con managed node group en subredes privadas
module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.30"

  name               = local.cluster_name
  kubernetes_version = var.kubernetes_version

  # Endpoint publico para kubectl local y los runners de GitHub (autenticado con IAM)
  endpoint_public_access                   = true
  enable_cluster_creator_admin_permissions = true

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # Ahorro de creditos: sin llave KMS propia y solo los logs del plano de control necesarios
  create_kms_key                         = false
  encryption_config                      = null
  enabled_log_types                      = ["api", "authenticator"]
  cloudwatch_log_group_retention_in_days = 3

  addons = {
    vpc-cni = {
      before_compute = true
    }
    eks-pod-identity-agent = {
      before_compute = true
    }
    kube-proxy = {}
    coredns    = {}

    # Fase 3: volumenes EBS para PostgreSQL
    aws-ebs-csi-driver = {
      pod_identity_association = [{
        role_arn        = aws_iam_role.pod_identity["ebs-csi"].arn
        service_account = "ebs-csi-controller-sa"
      }]
      configuration_values = jsonencode({
        controller = {
          extraVolumeTags = local.tags
        }
      })
    }

    # Fase 9: Container Insights y logs de contenedores hacia CloudWatch
    amazon-cloudwatch-observability = {
      pod_identity_association = [{
        role_arn        = aws_iam_role.pod_identity["cloudwatch"].arn
        service_account = "cloudwatch-agent"
      }]
      # Se apaga el auto-monitoreo de Application Signals: no se usa y consume recursos
      configuration_values = jsonencode({
        manager = {
          applicationSignals = {
            autoMonitor = {
              monitorAllServices = false
            }
          }
        }
      })
    }
  }

  eks_managed_node_groups = {
    app = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = [var.instance_type]
      subnet_ids     = module.vpc.private_subnets

      min_size     = var.node_min
      max_size     = var.node_max
      desired_size = var.node_desired
    }
  }

  # El pipeline solo puede modificar objetos del namespace de la aplicacion
  access_entries = {
    github_actions = {
      principal_arn = aws_iam_role.github_actions.arn
      policy_associations = {
        deploy = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
          access_scope = {
            type       = "namespace"
            namespaces = [var.namespace]
          }
        }
      }
    }
  }

  tags = local.tags
}

# Se crean con Terraform para que "destroy" tambien las elimine
resource "aws_cloudwatch_log_group" "container_insights" {
  for_each = toset(["application", "dataplane", "host", "performance"])

  name              = "/aws/containerinsights/${local.cluster_name}/${each.key}"
  retention_in_days = 3
}
