# STL のダウンロード。出力用の細かいメッシュをここで作り直す。
# 貯金箱では、本体とふたを並べた 1 つの STL のほかに、別々の STL も選べる。
# props: store (ParamStore)
class DownloadBar < Funicular::Component
  LABELS = { "all" => "STLをダウンロード", "body" => "本体だけ", "lid" => "ふただけ" }

  def initialize_state
    { busy: nil, note: "", bank: props[:store].params["bank"] == 1 }
  end

  def component_mounted
    props[:store].subscribe do |params|
      bank = params["bank"] == 1
      patch(bank: bank) if bank != state[:bank]
    end
  end

  def start(part)
    return if state[:busy]
    patch(busy: part, note: "STL を作っています…")
    # 画面の更新を先に済ませてから、重い計算を始める
    JS.global.setTimeout(30) { Bridge.guard("export") { export(part) } }
  end

  def export(part)
    t0 = Bridge.now
    params = props[:store].params
    part = "all" if params["bank"] != 1
    mesh = Haniwa.build(params, "export", part)
    name = Haniwa::Params.filename(params, part)
    parts = Bridge.byte_parts(Haniwa::STL.chunks(mesh, "HaniwaGen #{Haniwa::Params.summary(params)}"))
    size = Bridge.js.download(parts, name)
    sec = ((Bridge.now - t0) / 100.0).round / 10.0
    patch(busy: nil, note: "#{name}（#{mesh.triangle_count} 三角形・#{(size / 1024.0 / 1024.0).round(1)} MB・#{sec} 秒）")
  rescue Exception => e
    patch(busy: nil, note: "STL を作れませんでした: #{e.message}")
  end

  def button_for(part, klass)
    busy = state[:busy]
    button(type: "button", id: part == "all" ? "download" : "download-#{part}", class: klass, key: part,
           disabled: !busy.nil?, onclick: ->(e) { start(part) }) do
      busy == part ? "生成中…" : LABELS[part]
    end
  end

  def render
    div(class: "download") do
      button_for("all", "primary")
      if state[:bank]
        span(class: "download-parts", key: "parts") do
          button_for("body", "secondary")
          button_for("lid", "secondary")
        end
      end
      span(class: "download-note", id: "download-note") { state[:note] }
    end
  end
end
