# const みたいな感じ
locals {
  lambda_name = "fitness-app-api"
}

# このロールを使えるのは Lambda だけ、と決める（信頼ポリシー）
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

# Lambda が動くときの権限のまとまり（ロール）
resource "aws_iam_role" "lambda" {
  name               = "fitness-app-lambda-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

# ログを書く権限と、VPC に入る権限（AWS が用意したもの）
resource "aws_iam_role_policy_attachment" "lambda_vpc" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# ログの置き場所。先に作って保存期間を決める（無期限だと料金が増え続ける）
resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.lambda_name}"
  retention_in_days = 14
}

# Lambda 本体
resource "aws_lambda_function" "api" {
  function_name = local.lambda_name
  role          = aws_iam_role.lambda.arn

  runtime       = "provided.al2023" # 自分で用意した実行ファイルを動かす
  handler       = "bootstrap"       # zip の中で実行するファイル
  architectures = ["arm64"]         # make build-lambda の GOARCH と揃える

  filename         = "${path.module}/../../bin/lambda.zip"                   # make build-lambda で作る
  source_code_hash = filebase64sha256("${path.module}/../../bin/lambda.zip") # zip が変わったら更新する

  # Lambda Web Adapter（JSON と HTTP を変換する）
  layers = ["arn:aws:lambda:ap-northeast-1:753240598075:layer:LambdaAdapterLayerArm64:30"]

  memory_size = 256 # MB
  timeout     = 15  # 秒（API Gateway の 30 秒より短く）

  # reserved_concurrent_executions = 10 # アカウントの上限が 1,000 に上がったら有効にする

  # プライベートサブネットに置き、lambda-sg を付ける
  vpc_config {
    subnet_ids         = [aws_subnet.private_1a.id, aws_subnet.private_1c.id]
    security_group_ids = [aws_security_group.lambda.id]
  }

  environment {
    variables = {
      DB_HOST                      = aws_db_instance.main.address
      DB_PORT                      = tostring(aws_db_instance.main.port)
      DB_USER                      = aws_db_instance.main.username
      DB_PASSWORD                  = random_password.db.result
      DB_NAME                      = aws_db_instance.main.db_name
      DB_SSLMODE                   = "require"
      FIREBASE_PROJECT_ID          = var.firebase_project_id
      AWS_LWA_READINESS_CHECK_PATH = "/health" # Web Adapter が起動確認に叩く道
    }
  }

  # 権限とロググループができてから Lambda を作る
  depends_on = [
    aws_iam_role_policy_attachment.lambda_vpc,
    aws_cloudwatch_log_group.lambda,
  ]
}
