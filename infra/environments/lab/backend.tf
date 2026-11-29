# Estado remoto definido de forma parcial. Los valores concretos se inyectan
# con `terraform init -backend-config=backend.hcl` para no acoplar el código a
# una cuenta AWS. Copia backend.hcl.example como backend.hcl (ignorado por Git).
terraform {
  backend "s3" {}
}
