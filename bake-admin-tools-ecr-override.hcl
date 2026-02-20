variable "ECR_BASE" {}
variable "ECR_VERSION" {}

target "admin-tools" {
  tags = [
    "${ECR_BASE}:${ECR_VERSION}",
    "${ECR_BASE}:latest",
  ]
}
