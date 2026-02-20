variable "ECR_BASE" {}
variable "ECR_VERSION" {}

target "server" {
  tags = [
    "${ECR_BASE}:${ECR_VERSION}",
    "${ECR_BASE}:latest",
  ]
}
