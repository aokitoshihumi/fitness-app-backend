# 外から渡す値（中身は gitignore 済みの terraform.tfvars に書く）
variable "firebase_project_id" {
  description = "Firebase のプロジェクト ID（ID トークンの検証に使う）"
  type        = string
}
