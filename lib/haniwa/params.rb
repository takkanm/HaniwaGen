module Haniwa
  # 埴輪の設定。キーは URL のハッシュにそのまま使うので短くしている。
  # 値は整数か文字列だけ。
  module Params
    # [キー, 種類, 初期値, 範囲または選択肢]
    SPECS = [
      ["h", "int", 80, [50, 150]],
      ["g", "int", 50, [0, 100]],
      ["body", "enum", "straight", ["straight", "flared"]],
      ["taga", "int", 1, [0, 3]],
      ["head", "enum", "round", ["round", "mizura", "helmet", "shimada", "hat", "crown"]],
      ["eye", "enum", "almond", ["almond", "round", "slit", "smile"]],
      ["es", "int", 50, [0, 100]],
      ["ey", "int", 50, [0, 100]],
      ["eg", "int", 50, [0, 100]],
      ["mouth", "enum", "round", ["round", "oval", "open", "frown"]],
      ["ms", "int", 50, [0, 100]],
      ["my", "int", 50, [0, 100]],
      ["nose", "enum", "small", ["none", "small", "high"]],
      ["arms", "enum", "none", ["none", "both", "one", "hips", "chest"]],
      ["neck", "int", 0, [0, 1]],
      ["tasuki", "int", 0, [0, 1]],
      ["belt", "int", 0, [0, 1]],
      ["armor", "int", 0, [0, 1]],
      ["ana", "int", 0, [0, 1]],
      ["hake", "int", 1, [0, 1]],
      ["bank", "int", 0, [0, 1]]
    ]

    PRESETS = {
      # 「踊る人々」: 一本の筒に丸い目と口、片手を上げる
      "dancer" => { "h" => 80, "g" => 40, "body" => "straight", "taga" => 0, "head" => "round",
                    "eye" => "round", "es" => 40, "ey" => 50, "eg" => 55,
                    "mouth" => "round", "ms" => 45, "my" => 50, "nose" => "small", "arms" => "one" },
      # 「武人」: 衝角付冑と短甲、手を腰に当てる
      "warrior" => { "h" => 100, "g" => 55, "body" => "flared", "taga" => 2, "head" => "helmet",
                     "eye" => "almond", "es" => 50, "ey" => 50, "eg" => 50,
                     "mouth" => "oval", "ms" => 35, "my" => 50, "nose" => "high", "arms" => "hips",
                     "belt" => 1, "armor" => 1, "ana" => 1 },
      # 「巫女」: 島田髷にたすきと首飾り、胸の前で手を合わせる
      "miko" => { "h" => 90, "g" => 50, "body" => "flared", "taga" => 1, "head" => "shimada",
                  "eye" => "almond", "es" => 55, "ey" => 50, "eg" => 50,
                  "mouth" => "round", "ms" => 30, "my" => 50, "nose" => "small", "arms" => "chest",
                  "neck" => 1, "tasuki" => 1, "ana" => 1 }
    }

    def self.defaults
      out = {}
      SPECS.each { |s| out[s[0]] = s[2] }
      out
    end

    def self.spec(key)
      SPECS.each { |s| return s if s[0] == key }
      nil
    end

    # 範囲外や未知の値を初期値・上下限に直した、完全な設定を返す
    def self.normalize(input)
      out = {}
      SPECS.each do |s|
        key = s[0]
        v = input[key]
        if v.nil?
          out[key] = s[2]
        elsif s[1] == "int"
          out[key] = Haniwa.clamp(v.to_i, s[3][0], s[3][1])
        else
          out[key] = s[3].include?(v.to_s) ? v.to_s : s[2]
        end
      end
      # 貯金箱では投入口を頭に収めるため、高さに下限を設ける
      out["h"] = Bank::MIN_HEIGHT if out["bank"] == 1 && out["h"] < Bank::MIN_HEIGHT
      out
    end

    def self.preset(name)
      normalize(PRESETS[name] || {})
    end

    def self.encode(params)
      parts = []
      SPECS.each { |s| parts << "#{s[0]}=#{params[s[0]]}" }
      parts.join("&")
    end

    # "#h=80&eye=round" のような文字列から設定を作る。壊れた値は初期値になる
    def self.decode(text)
      raw = {}
      str = text.to_s
      str = str[1, str.size - 1] if str.size > 0 && str[0] == "#"
      str.to_s.split("&").each do |pair|
        kv = pair.split("=")
        raw[kv[0]] = kv[1] if kv.size == 2 && !spec(kv[0]).nil?
      end
      normalize(raw)
    end

    def self.random(seed)
      rng = Rng.new(seed)
      out = {}
      SPECS.each do |s|
        key = s[0]
        if s[1] == "enum"
          out[key] = rng.pick(s[3])
        elsif key == "bank"
          out[key] = 0 # 貯金箱にするかどうかは、ランダムでは変えない
        elsif key == "h"
          out[key] = rng.int(60, 120)
        elsif s[3][1] == 100
          out[key] = rng.int(20, 80)
        elsif s[3][1] == 1
          out[key] = rng.int(0, 2) == 0 ? 1 : 0
        else
          out[key] = rng.int(s[3][0], s[3][1])
        end
      end
      out
    end

    # ファイル名に入れる設定の要約
    def self.summary(params)
      text = "h#{params['h']}-#{params['head']}-#{params['eye']}-#{params['mouth']}-#{params['arms']}"
      params["bank"] == 1 ? text + "-bank" : text
    end

    # part が "body" か "lid" なら、ファイル名の最後に付ける
    def self.filename(params, part = "all")
      suffix = part == "all" ? "" : "-#{part}"
      "haniwa-#{summary(params)}#{suffix}.stl"
    end
  end
end
