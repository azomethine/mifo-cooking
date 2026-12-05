# Mifo cooking

Mifoが作った料理を、食材・作り方（文字）・手順ごとの写真と動画でまるごと記録し、
公開してみんなの料理に役立ててもらうための iPhone 向け Web アプリ（PWA）です。

## しくみ
- `index.html`：本番アプリ（Supabase にレシピ・感想・ログインを保存）
- `demo.html`：サーバーなしで動く試作（サンプルデータ）
- `supabase/schema.sql`：Supabase の表と権限（SQL Editor で実行）
- 写真は Supabase Storage（`photos`）に縮小して保存、動画は Google Drive のリンクを手順に貼る
- ログインはメール＋パスワード。管理者（Mifo）は `profiles.is_admin = true`
- ほかの人の投稿は「確認待ち」→ Mifo が「公開する」で「みんなのレシピ」へ

![画面](docs/screens/screens.png)

## iPhoneに入れる
Cloudflare Workers で公開した URL（`https://mifo-cooking.<アカウント名>.workers.dev`）を iPhone の Safari で開き、共有ボタン →「ホーム画面に追加」。

## 公開のしくみ
`main` に変更が入ると GitHub Actions（`deploy-cloudflare`）がサイト用のファイルを Cloudflare Workers に送ります。
リポジトリの Secrets に `CLOUDFLARE_API_TOKEN` と `CLOUDFLARE_ACCOUNT_ID` が必要です（未設定ならスキップ）。

## 予定
1. ~~ホーム画面に追加できるPWA化（manifest・アイコン）~~ 済
2. Supabase に保存（写真はストレージ、動画は Google Drive のリンク）し、公開ページを誰でも見られるURLにする
3. 公開ページからの感想を Supabase に保存する
