# 入口（HTTPAPI）
resource "aws_apigatewayv2_api" "main" {
  name          = "fitness-app-api"
  protocol_type = "HTTP"
}

# 届いたリクエストをLambdaに渡す
resource "aws_apigatewayv2_integration" "lambda" {
  api_id                 = aws_apigatewayv2_api.main.id       # 上で作った API に付ける
  integration_type       = "AWS_PROXY"                        # リクエストを加工せずそのまま渡す
  integration_uri        = aws_lambda_function.api.invoke_arn # 渡す先の Lambda
  payload_format_version = "2.0"                              # Lambda に渡す JSON の形式（HTTP API の新しい方）
}

# API GatewayがLambdaを呼んで良いという許可
resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowAPIGatewayInvoke"                          # この許可の名前（自由に付けてよい）
  action        = "lambda:InvokeFunction"                          # 許すこと：Lambda を呼び出す
  function_name = aws_lambda_function.api.function_name            # 呼ばれる側の Lambda
  principal     = "apigateway.amazonaws.com"                       # 呼ぶ側：API Gateway というサービス
  source_arn    = "${aws_apigatewayv2_api.main.execution_arn}/*/*" # その中でも、この API からだけ（/*/* は全ステージ・全ルート）
}

# Firebase の ID トークンを入口で確かめる
resource "aws_apigatewayv2_authorizer" "firebase" {
  api_id           = aws_apigatewayv2_api.main.id
  name             = "firebase"                        # このチェック係の名前（自由に付けてよい）
  authorizer_type  = "JWT"                             # トークン（JWT）の中身を見て確かめる方式
  identity_sources = ["$request.header.Authorization"] # トークンの場所：Authorization ヘッダー

  # 「本物の Firebase トークンか」を判断する条件
  jwt_configuration {
    issuer   = "https://securetoken.google.com/${var.firebase_project_id}" # 発行者：自分の Firebase プロジェクトが発行したもの
    audience = [var.firebase_project_id]                                   # 宛先：自分のアプリ向けに発行されたもの
  }
}

# 死活確認はログイン不要
resource "aws_apigatewayv2_route" "health" {
  api_id    = aws_apigatewayv2_api.main.id
  route_key = "GET /health"                                            # どのリクエストを受けるか：GET で /health に来たもの
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}" # 受けたら Lambda に渡す（上の integration を使う）
}

# /api 以下はすべてトークン必須
resource "aws_apigatewayv2_route" "api" {
  api_id             = aws_apigatewayv2_api.main.id
  route_key          = "ANY /api/{proxy+}"                                      # どのメソッドでも、/api/ から始まる道ならすべて受ける
  target             = "integrations/${aws_apigatewayv2_integration.lambda.id}" # 受けたら Lambda に渡す
  authorization_type = "JWT"                                                    # トークンのチェックをする
  authorizer_id      = aws_apigatewayv2_authorizer.firebase.id                  # チェック係：上で作った Firebase のもの
}

# 公開する段階。変更は自動で反映する
resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.main.id
  name        = "$default" # 特別な名前：URL にステージ名が付かない（/prod/ などが入らない）
  auto_deploy = true       # route などを変えたら、手で公開し直さなくても反映される

  # 叩かれすぎ対策（1秒あたり10回、瞬間的には20回まで）
  default_route_settings {
    throttling_rate_limit  = 10 # ふだんの上限：1秒あたり10回まで
    throttling_burst_limit = 20 # 一瞬だけなら20回までまとめて受ける。超えたら 429 を返す
  }
}