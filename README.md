# HaniwaGen

顔・腕・装飾などのパーツを選んで人物埴輪をデザインし、3Dプリント用の STL をダウンロードできる Web アプリです。

- 画面とロジックは Ruby（[PicoRuby.wasm](https://github.com/picoruby/picoruby) と SPA フレームワーク [Funicular](https://github.com/picoruby/funicular)）で書いています。
- サーバは不要です。`public/` を静的サイトとして置くだけで動きます。
- 想定プリンタは Bambu Lab A1 mini（造形範囲 180×180×180 mm、ノズル 0.4 mm）です。

公開版: https://takkanm.github.io/HaniwaGen/

## 使い方とダウンロード

1. 左のパネルでパーツを選びます。プリセット（「踊る人々」風・「武人」風・「巫女」風）やランダムから始めることもできます。
2. 右のプレビューで形を確かめます。ドラッグで回転、ホイールで拡大・縮小、「視点を戻す」で最初の向きに戻ります。
3. プレビューの下のボタンで STL を保存します。

| ボタン | 保存されるもの | ファイル名の例（「踊る人々」風） |
|---|---|---|
| STLをダウンロード | 埴輪 1 体。貯金箱のときは、本体とふたを並べた 1 つの STL | `haniwa-h80-round-round-round-one.stl` |
| 本体だけ（貯金箱のときだけ表示） | 本体と腕 | `haniwa-h80-round-round-round-one-bank-body.stl` |
| ふただけ（貯金箱のときだけ表示） | ねじ式のふた（台座）。原点に置いてある | `haniwa-h80-round-round-round-one-bank-lid.stl` |

- ファイル名には、高さ・頭部・目・口・腕の設定と、貯金箱なら `-bank` が入ります。
- STL はバイナリ形式で、単位は mm です。底が z = 0 の平らな面なので、Bambu Studio などにそのまま読み込んで立てた向きで印刷できます。サポートは不要です。
- 貯金箱で本体とふたを別の色や別の設定で印刷したいとき、片方だけ作り直したいときは、「本体だけ」「ふただけ」を使ってください。並べた STL を Bambu Studio で読み込み、「オブジェクトに分割」で分けることもできます。
- 出力用の細かいメッシュをその場で作るので、保存には 1〜2 秒かかります。貯金箱の STL は 20MB 前後になります。

### 設定の共有と保存

- 「URLを共有」を押すと、いまの設定をすべて含む URL を共有シートで送るか、クリップボードにコピーします。その URL を開くと同じ埴輪が再現されます。
- 設定は URL の `#` より後ろに入っていて、操作するたびに更新されます。ブラウザのアドレスバーの URL をそのまま使うこともできます。
- 最後に使った設定はブラウザ（localStorage）にも保存され、次に URL なしで開いたときに復元されます。

## ローカルで動かす

Ruby（3.2 以降）と rake があれば動きます。Node.js は不要です。

```bash
rake serve
```

http://localhost:8765 を開きます。`rake serve` は最初に `rake build` を実行します。Ruby のソースを変えたら、`rake build` をやり直してページを再読み込みしてください。

| コマンド | 内容 |
|---|---|
| `rake test` | 形状生成のテスト（CRuby + minitest） |
| `rake build` | `lib/` と `app/` の Ruby を連結して `public/app.rb` を作る |
| `rake serve` | ビルドして `public/` を配信する（`PORT` でポートを変更） |
| `rake stl` | 各プリセットの STL（通常と貯金箱）を `tmp/stl/` に書き出す |
| `rake stl:check` | 書き出した STL を trimesh で検査する |

## 構成

```
lib/haniwa/      形状生成（UI に依存しない純粋な Ruby。CRuby でも PicoRuby でも動く）
  profile.rb       回転体としての輪郭（裾・首・頭・帽子）
  features.rb      半径マップに足すくぼみと盛り上がり（目・口・鼻・みずら・帯・首飾り）
  body.rb          半径マップ r(φ, z) から頭と胴の閉じたメッシュを作る
  tube.rb, arms.rb 腕（経路に沿った筒。本体とは別の閉じたソリッド）
  bank.rb          貯金箱（空洞・投入口・ねじ式のふた）の寸法と、ふたの形
  mesh.rb, stl.rb  メッシュの入れ物とバイナリ STL の書き出し
  params.rb        設定の定義、URL 用のエンコード、プリセット、ランダム生成
  builder.rb       設定からメッシュを組み立てる入口（Haniwa.build）
app/             Funicular のコンポーネント
  param_store.rb   現在の設定を持ち、変更を知らせる
  fields.rb, control_panel.rb  パーツ選択パネル
  preview_pane.rb  3D プレビュー
  download_bar.rb  STL ダウンロード
  share_button.rb  設定を含む URL の共有
  haniwa_root.rb   全体の配置、URL と localStorage への保存
  bridge.rb        JS とのやり取り
public/          配信するファイル（index.html, viewer.js, style.css, vendor/）
sources.txt      連結する順番（ブラウザ用のビルドと CRuby のテストで共通）
test/            minitest
spike/           最初に作った試作（スライダー、Blob ダウンロード、速度計測）
```

描画とファイル保存だけを JS（`public/viewer.js`、three.js）が受け持ちます。メッシュと STL のバイト列は Ruby が作ります。

## 形状と印刷しやすさ

実物の人物埴輪に似せて、次のように作っています。

- 下から「円筒の台 → 衣の裾 → 腰 → 肩 → 首 → 頭」と積みます。台には突帯（タガ）と丸い透かし孔を付けられます。
- 目・口・透かし孔は、縁を立てて深く（2.5 mm 以上、半径の 4 割まで）へこませた「くぼみ」です。切り抜いた穴に見えますが貫通はしていないので、中実のまま水密なメッシュになります。
- 鼻は眉間から下へ伸びる稜線で、眉のひさしとつながって T 字になります。耳は小さな輪です。
- 頭部は丸頭・みずら（肩まで垂れる髪の束）・衝角付冑（衝角としころ付き）・島田髷・とんがり帽子・平らな冠から選べます。
- 表面には縦のハケ目（細い筋）を入れられます。
- 腕は細い棒で、これだけが別の閉じたソリッドです。根元を本体にめり込ませています。

サポートなしで立てて印刷できるよう、次の決まりを守っています。

- 頭と胴は 1 枚の閉じたメッシュで、顔や髪型・冑もその中で作ります。継ぎ目がなく、盛り上がりの下側を 45° の斜面にできます。
- 底は z = 0 の平面です。中は中実で、内部はスライサーのインフィルに任せます。
- 腕のうち本体の外に出る部分は、水平から 50° 以上の傾きにしています。胸の前で合わせる腕だけは、体に 8 割埋めたうえで約 39° にゆるめています（手を胸の高さに保つため）。
- くぼみの天井など小さい面は 45° を超えます。テストでは、45° を超える面が全体の面積の 2% 未満であることを条件にしています。

## 貯金箱

「貯金箱にする（500円玉）」をオンにすると、次のように作ります。

- 本体を中空にします（壁の厚さ 3mm）。空洞の天井は 45° の円すいで、サポートなしで印刷できます。
- 頭の後ろに 500 円玉（直径 26.5mm、厚さ 1.8mm）の投入口を開けます。外から内へ下る斜めのトンネルで、硬貨は寝かせて入れると中へ滑り込み、首を通って底まで落ちます。投入口は頭の空洞がいちばん広い高さに置くので、幅（角度）はできるだけ小さくなります。
- 底は開いていて、内側にめねじ（ピッチ 4mm、2.5 回転）を切ります。ふたは台座を兼ねた円盤で、本体の底より 2mm 外に出た縁にぎざぎざを付けて回しやすくしています。ねじ山は 45° の台形で、本体・ふたとも立てたままサポートなしで印刷できます。すき間は半径方向 0.3mm です。
- ふたは本体の横（入らなければ後ろ）に並べ、同じ STL に入れます。1 回の印刷で両方できます。「本体だけ」「ふただけ」のボタンで、別々の STL（ファイル名の最後が `-body` / `-lid`）としても保存できます。

500 円玉が通るよう、寸法を自動で調整します。

| 項目 | 内容 |
|---|---|
| 胴の太さ | 半径 21mm 以上（「胴の太さ」スライダーで 21〜27mm の範囲を動かせます。元の太さの方が大きければそちら） |
| 高さ | 80mm 以上（投入口の上に、空洞の 45° の天井が入る高さ） |
| 取り出し口 | ねじ山の内径が 28mm 以上（500 円玉を取り出せる） |
| 目・口・透かし孔 | くぼみの深さを 1.6mm までにし、壁を突き抜けないようにする |
| 腕 | 根元を壁の中で曲げ、空洞に 1mm より深く突き出さないようにする |

### 印刷するときの注意

Bambu Studio で読み込むと、投入口の上の縁について「floating cantilever」の警告が出ます。サポートは**オフのまま**で印刷してください。曲面の壁に開けた穴の上の縁では、最初の 0.4mm ほどの細い帯が宙に浮いた状態から積まれるためで、投入口の内側の上の縁が少し垂れることがあります。

## 検証

`rake test` で次を確認します。

- 水密であること（どの辺もちょうど 2 つの三角形に、逆向きで共有されている）
- 法線が外向きであること（シェルごとの符号付き体積が正）
- 高さが指定どおりで底が z = 0 にあること、縮退した三角形がないこと
- 張り出しの面積比、ランダム生成 40 通り、PicoRuby の上限（配列・文字列の大きさ）

STL そのものは次の手順で検査します。

```bash
pip install trimesh numpy scipy networkx
rake stl:check
```

重なった複数のシェルを Bambu Studio が 1 つのオブジェクトとして扱えるかは、コマンドラインのスライスで確かめられます（A1 mini・0.20mm Standard・サポートなし）。3 つのプリセットとも、警告なしでスライスできることを確認済みです。

```bash
P="/Applications/BambuStudio.app/Contents/Resources/profiles/BBL"
/Applications/BambuStudio.app/Contents/MacOS/BambuStudio \
  --load-settings "$P/machine/Bambu Lab A1 mini 0.4 nozzle.json;$P/process/0.20mm Standard @BBL A1M.json" \
  --load-filaments "$P/filament/Bambu PLA Basic @BBL A1M.json" \
  --arrange 1 --slice 0 --outputdir tmp/slice --export-3mf dancer.3mf tmp/stl/dancer.stl
```

画面で確かめる場合は、STL を読み込んでスライスし、プレビューで腕の付け根が本体とつながっていること、「非多様体の辺」の警告が出ないことを見てください。

## デプロイ

### GitHub Pages

`.github/workflows/pages.yml` が、`main` への push のたびにテストとビルドを行い、`public/` を公開します。リポジトリの Settings → Pages で Source を「GitHub Actions」にしてください。

### Cloudflare Pages

- Build command: `rake build`
- Build output directory: `public`

`public/app.rb` はビルドで作るファイルなので、リポジトリには入れていません。

## PicoRuby.wasm で気をつけること

`@picoruby/wasm-wasi` 4.0.5（Funicular 同梱）を `public/vendor/picoruby/` に置いています。

- Array は 131,072 要素まで、String は 1 MB までです。メッシュは小分けの配列で持ち、STL も小さなバイト列の配列として作ります。
- Float は 1 つずつがヒープ上のオブジェクトです。頂点を float32 のバイト列に詰めて持つと、GC の時間が大きく減ります。
- `flat_map` `each_with_object` `each_slice` `sum` `zip` `sort_by` `clamp` `Struct` などがありません。`lib/haniwa/` は `while` と基本的な配列操作だけで書いています。
- バイナリを JS に渡す公開 API がないため、内部メソッド `JS::BLE._string_to_uint8array` を使っています（`app/bridge.rb` の 1 か所。なければ数値の配列で渡します）。
- 親コンポーネントを `patch` すると子も描き直され、イベントの付け直しが起きます。設定は `ParamStore` で持ち、入力欄ごとに自分だけを `patch` しています。
- JS から呼ばれるブロック（`setTimeout` など）の中で例外を投げると、別の `NameError` に化けます。`Bridge.guard` で受けてコンソールに出しています。

## ライセンス

同梱している PicoRuby.wasm と three.js は、それぞれ MIT License です（`public/vendor/` を参照）。
