# Andes Market en Amazon EKS (S09 · AP7)

Aplicación de 3 capas (Nginx, API Node.js, PostgreSQL) sobre Amazon EKS, creada con Terraform.

> **Nota:** la entrega se ejecutó en **local con minikube**, no en AWS. Los pasos de EKS de este documento describen el diseño y no se ejecutaron.

**Informe:** [docs/informe.pdf](docs/informe.pdf)

**Video:** https://youtu.be/IYtyP-q2YIY

![Arquitectura](docs/arquitectura.svg)

## Estructura

| Carpeta | Contenido |
|---|---|
| `infra/` | Terraform: VPC, EKS, node group, IAM (Pod Identity y OIDC), ECR. `infra/budget/` crea la alerta de 10 USD |
| `apps/` | Código y Dockerfile de `frontend` y `api` |
| `k8s/` | Kustomize: `base`, `overlays/eks` y `overlays/local` |
| `.github/workflows/` | Pipeline que construye, publica y despliega la API |
| `load-test/` | Prueba de carga (k6) y bucle de `curl` |
| `scripts/` | Crear, desplegar, destruir y verificar |
| `docs/` | Informe, guía de evidencias y diagrama |

## Requisitos

PowerShell 7, AWS CLI v2, Terraform ≥ 1.6, kubectl 1.36 (o una versión menor de diferencia), Helm, Docker Desktop, Git, GitHub CLI y k6.

## Prueba local (gratis)

```powershell
./scripts/local.ps1
kubectl port-forward -n andes-prod service/frontend 8080:80   # http://localhost:8080
minikube stop -p andes
```

## Preparación (una sola vez)

1. Iniciar sesión sin llaves fijas y comprobar la cuenta:
   ```powershell
   aws login --region us-east-1
   aws sts get-caller-identity
   ```
2. Crear el repositorio en GitHub y obtener los IDs:
   ```powershell
   gh auth login
   git init -b main
   git add .
   git status                      # revisar: no debe aparecer ningún .tfvars ni .tfstate
   git commit -m "Infraestructura y aplicacion AP7"
   gh repo create andes-eks-lizarbe --private --source . --push
   gh api users/cesializarbe-sys --jq .id
   gh api repos/cesializarbe-sys/andes-eks-lizarbe --jq .id
   ```
3. Crear `infra/terraform.tfvars` a partir de `terraform.tfvars.example`.
4. Crear la alerta de presupuesto (queda activa aunque se destruya el clúster):
   ```powershell
   terraform -chdir=infra/budget init
   terraform -chdir=infra/budget apply -var "email=TU_CORREO" -var "alumno=lizarbe-TUNOMBRE"
   ```

## Crear todo

```powershell
./scripts/up.ps1
gh variable set AWS_ROLE_ARN --body (terraform -chdir=infra output -raw github_actions_role_arn)
gh workflow run deploy-api.yml    # a partir de aquí, cada push a main despliega
```

`up.ps1` aplica Terraform, instala metrics-server y AWS Load Balancer Controller con Helm, publica las imágenes `v1.0.0` en ECR, crea el Secret con una clave aleatoria, despliega la aplicación y muestra la URL del ALB. La variable `AWS_ROLE_ARN` se configura solo la primera vez.

## Destruir todo (al terminar cada jornada)

```powershell
./scripts/down.ps1
```

Borra el Ingress y los volúmenes antes de ejecutar `terraform destroy`, y verifica que no queden recursos. Para repetir solo la verificación: `./scripts/verify-clean.ps1`.

> No borres `infra/terraform.tfstate` mientras exista infraestructura: sin ese archivo Terraform no puede destruirla.

## Decisiones de diseño

- **Pod Identity** para el Load Balancer Controller, EBS CSI y el agente de CloudWatch; **OIDC** para GitHub Actions, limitado a la rama `main` y al namespace `andes-prod`.
- **Sin secretos en Git:** `scripts/create-secret.ps1` genera la clave de PostgreSQL.
- **Actualización sin cortes:** `maxUnavailable: 0`, readiness gate del ALB, `preStop` y apagado ordenado.
- **Ahorro:** un solo NAT Gateway, retención de logs de 3 días y sin llave KMS propia.
- **Imágenes sin root:** UID 1000 (API) y 101 (Nginx).

## Fuentes

- Código de la aplicación y de la infraestructura elaborado con asistencia de Claude Code (IA).
- Módulos [terraform-aws-modules/vpc](https://github.com/terraform-aws-modules/terraform-aws-vpc) y [terraform-aws-modules/eks](https://github.com/terraform-aws-modules/terraform-aws-eks).
- Política IAM oficial del [AWS Load Balancer Controller v3.7.0](https://github.com/kubernetes-sigs/aws-load-balancer-controller/tree/v3.7.0/docs/install).
