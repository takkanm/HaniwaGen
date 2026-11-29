module Haniwa
  # 貯金箱。本体を中空にし、頭の後ろに 500 円玉の投入口、底にねじ式のふたを付ける。
  #
  # - 中の空洞は、外側の輪郭を WALL だけ内側にずらした回転体。天井は 45 度の円すいにして
  #   サポートなしで印刷できるようにする (下から見て、空洞が上に向かって 45 度より速く細くならない)。
  # - 投入口は頭の後ろの横長の穴。外から内へ下る斜めのトンネルにする。天井が斜めなので
  #   橋渡し (ブリッジ) なしで印刷でき、500 円玉も中へ滑り込む。硬貨はそのまま首を通って下に落ちる。
  # - 底は開いていて、内側にめねじを切る。ふたは台座を兼ねた円盤で、おねじの栓が付く。
  #   ふたは本体の横に並べて、同じ STL に入れる (1 回の印刷で両方できる)。
  module Bank
    COIN_DIAMETER = 26.5 # 500 円玉の直径 (mm)
    WALL = 3.0           # 壁の厚さ
    INDENT_MAX = 1.6     # 目・口などのくぼみの深さの上限 (壁を突き抜けないように)
    SLOT_WIDTH = 28.5    # 投入口の幅 (空洞側で測る)
    SLOT_HEIGHT = 4.0    # 投入口の高さ。外から内へ同じだけ下る (斜めに測ったすき間は 2.4mm、500 円玉の厚さは 1.8mm)
    R_SLOT = 15.2        # 投入口の高さでの空洞の半径の下限
    R_PASS = 14.0        # 投入口から底までの空洞の半径の下限 (硬貨が通る)
    # 空洞が上に向かって細くなるときの、高さ 1mm あたりの半径の減り (1.0 で 45 度)
    CEIL_SLOPE = 1.0
    MIN_HEIGHT = 80      # 投入口を頭に収めるための高さの下限 (すべての頭の形で 76mm 以上が必要)

    # ねじ (台形ねじ。山の斜面は 45 度弱で、サポートなしで印刷できる)
    PITCH = 4.0
    DEPTH = 1.0
    FLANK = 1.05         # 斜面の高さ方向の長さ
    CREST_BODY = 0.5     # めねじの山の頂の半幅
    CREST_LID = 0.3      # おねじの山の頂の半幅 (細くして軸方向のすき間を作る)
    CLEARANCE = 0.3      # 半径方向のすき間
    LEAD = 0.6           # 入口の面取り
    THREAD_H = 10.0      # めねじの長さ (2.5 回転)
    LID_GAP = 0.6        # 栓の先とめねじの終わりのすき間

    # ふた (台座)
    FLANGE_T = 3.0       # 台座の厚さ
    FLANGE_EXTRA = 2.0   # 本体の底より外に出る幅
    KNURL = 0.6          # 回しやすくするための縁のぎざぎざの深さ
    LID_SPACE = 6.0      # 本体とふたを並べるときの間隔
    BED = 175.0          # 並べたときに収めたい幅 (A1 mini の造形範囲 180mm)

    # 500 円玉が通る太さ。胴の太さのスライダーはこの上で効くようにする
    def self.min_radius(g)
      21.0 + 6.0 * g / 100.0
    end

    # 山の中心から s 離れた所の山の高さ (0..1)
    def self.tooth(s, crest)
      Haniwa.clamp((crest + FLANK - s) / FLANK, 0.0, 1.0)
    end

    # 右ねじのらせん上での位置 (0..PITCH)
    def self.phase(z, phi)
      u = z - PITCH * phi / TWO_PI
      u - (u / PITCH).floor * PITCH
    end

    # 本体の寸法の計画。輪郭 (Profile) から決まる
    class Plan
      STEP = 0.1

      # z_s0..z_s1 は空洞側の投入口、z_s1..z_s2 は外側の投入口の高さ
      attr_reader :pf, :r_out0, :r_root, :r_crest, :r_open, :z_c, :z_t, :z_apex, :z_s0, :z_s1, :z_s2, :lid_r

      def initialize(pf)
        @pf = pf
        @r_out0 = pf.radius(0.0)
        @r_root = @r_out0 - WALL        # めねじの谷
        @r_crest = @r_root - DEPTH      # めねじの山 (取り出し口の内径)
        @r_open = @r_root + LEAD        # 底の入口
        @z_c = @r_open - @r_crest       # 入口の 45 度の面取りの高さ
        @z_t = @z_c + THREAD_H          # めねじの上端
        @z_apex = pf.h - WALL           # 空洞の天井の頂点
        @lid_r = @r_out0 + FLANGE_EXTRA
        build_table
        find_slot
      end

      # 角度によらない空洞の半径 (45 度の制約をかける前)
      def raw(z)
        return @r_open - z if z <= @z_c
        return @r_root if z <= @z_t
        Haniwa.min2(@pf.radius(z) - WALL, @z_apex - z)
      end

      # 上から下へ、空洞が上に向かって 45 度より速く細くならないように半径を削る
      def build_table
        n = (@z_apex / STEP).floor
        @table = []
        k = 0
        while k <= n
          @table << 0.0
          k += 1
        end
        k = n
        prev = 0.0
        while k >= 0
          v = Haniwa.min2(raw(k * STEP), prev + STEP * CEIL_SLOPE)
          v = Haniwa.min2(v, (@z_apex - k * STEP) * CEIL_SLOPE)
          @table[k] = v
          prev = v
          k -= 1
        end
      end

      # 高さ z での空洞の半径 (めねじの山は含まない)
      def cavity(z)
        return 0.0 if z >= @z_apex
        k = (z / STEP).floor
        k = 0 if k < 0
        a = @table[k]
        b = k + 1 < @table.size ? @table[k + 1] : 0.0
        Haniwa.min2(a, b)
      end

      # 投入口は、頭の中で空洞がいちばん広い所のうち、いちばん上に置く。
      # 空洞が広いほど、硬貨を通すのに必要な穴の幅 (角度) が小さくて済む
      def find_slot
        best = R_SLOT - 0.3
        k = @table.size - 1
        while k >= 0
          top = k * STEP
          bottom = top - SLOT_HEIGHT
          # 空洞側の口は首まで下りてよい。外側の口 (top から上) は頭の後ろに来る
          break if bottom < @pf.z_nk || top < @pf.z_hd - 0.5 * (@pf.z_hd - @pf.z_nk)
          # 外側の投入口 (top..top+SLOT_HEIGHT) の上にも空洞と壁が要る
          w = top + 2.0 * SLOT_HEIGHT > @z_apex ? 0.0 : window_min(bottom, top)
          # トンネルの天井が 45 度より寝ないよう、壁が下る高さより厚い所には置かない
          w = 0.0 if @pf.radius(top + SLOT_HEIGHT) - cavity(top) > 0.95 * SLOT_HEIGHT
          # 0.3mm 以上広い所が見つかったときだけ下へ移す (同じくらいなら高い方)
          if w >= best + 0.3
            best = w
            @z_s1 = top
            @z_s0 = bottom
            @z_s2 = top + SLOT_HEIGHT
          end
          k -= 1
        end
        return if @z_s1
        raise ArgumentError, "貯金箱の投入口を置ける場所がありません (高さ #{@pf.h}mm)"
      end

      # 投入口の高さの範囲での、空洞の半径の最小値
      def window_min(bottom, top)
        m = 1.0e9
        z = bottom
        while z <= top + 1.0e-9
          c = cavity(z)
          m = c if c < m
          z += STEP
        end
        m
      end

      # 本体の内側の半径 (めねじの山を含む)
      def inner_radius(base, phi, z)
        return base if z <= @z_c || z > @z_t
        s = (Bank.phase(z, phi) - PITCH / 2.0).abs
        base - DEPTH * Bank.tooth(s, CREST_BODY)
      end

      # ふたの栓の半径。zb は組み立てたときの本体の高さ (ふたの台座の上面が 0)
      def lid_radius(phi, zb)
        root = @r_crest - CLEARANCE
        return root if zb <= @z_c
        m = Bank.phase(zb, phi)
        s = m < PITCH / 2.0 ? m : PITCH - m # 本体の谷 (山から半ピッチずれた所) が山の中心
        # 栓の根元では山を 45 度弱の傾きで立ち上げる (掛け算だと傾きが足し合わさるので小さい方をとる)
        fade = (zb - @z_c) / FLANK
        root + DEPTH * Haniwa.min2(Bank.tooth(s, CREST_LID), fade)
      end

      def lid_top
        @z_t - LID_GAP
      end

      # 本体の輪 (リング) を置く高さに足す値。
      # 投入口の範囲は、空洞側と外側で同じ数の輪になるよう等間隔に置く
      def extra_zs(dz)
        list = [@z_c, @z_t]
        m = (SLOT_HEIGHT / dz).ceil
        m = 2 if m < 2
        k = 0
        while k <= 2 * m
          list << @z_s0 + SLOT_HEIGHT * k / m
          k += 1
        end
        step = Haniwa.min2(dz, PITCH / 8.0)
        n = (THREAD_H / step).ceil
        i = 1
        while i < n
          list << @z_c + THREAD_H * i / n
          i += 1
        end
        list
      end
    end

    # 高さの一覧に特別な高さを差し込む。近すぎる既存の高さと、投入口の範囲の高さは捨てる
    def self.merge_zs(zs, extra, lo, hi)
      out = []
      zs.each do |z|
        near = z > lo - 0.05 && z < hi + 0.05
        extra.each { |e| near = true if (z - e).abs < 0.05 }
        out << z unless near
      end
      extra.each { |e| out << e }
      out.sort
    end

    # ふた (台座とおねじの栓) を作り、本体の横に並べる。at_origin なら原点に置く (ふただけの STL 用)
    def self.add_lid(mesh, plan, nt, dz, at_origin = false)
      box = mesh.bbox
      r = plan.lid_r
      if at_origin
        ox = 0.0
        oy = 0.0
      elsif box[3] + LID_SPACE + 2.0 * r - box[0] <= BED
        ox = box[3] + LID_SPACE + r
        oy = 0.0
      else
        ox = 0.0
        oy = box[4] + LID_SPACE + r
      end

      knurl_n = nt / 8
      zs = []
      rows = []
      flange = []
      i = 0
      while i < nt
        phi = TWO_PI * i / nt
        flange << r - KNURL * 0.5 * (1.0 - Math.cos(knurl_n * phi))
        i += 1
      end
      zs << 0.0
      rows << flange
      zs << FLANGE_T
      rows << flange

      step = Haniwa.min2(dz, PITCH / 8.0)
      zb_list = [0.0, plan.z_c]
      n = ((plan.lid_top - plan.z_c) / step).ceil
      k = 1
      while k <= n
        zb_list << plan.z_c + (plan.lid_top - plan.z_c) * k / n
        k += 1
      end
      zb_list.each do |zb|
        row = []
        i = 0
        while i < nt
          row << plan.lid_radius(TWO_PI * i / nt, zb)
          i += 1
        end
        zs << FLANGE_T + zb
        rows << row
      end
      Lathe.build(mesh, "lid", zs, rows, nt, ox, oy)
    end
  end

  # 回転体 (高さごとの半径の表) から閉じたソリッドを作る
  module Lathe
    def self.build(mesh, name, zs, rows, nt, ox, oy)
      mesh.begin_shell(name)
      sins = []
      coss = []
      i = 0
      while i < nt
        phi = TWO_PI * i / nt
        sins << Math.sin(phi)
        coss << Math.cos(phi)
        i += 1
      end
      first = mesh.vertex_count
      n = zs.size
      j = 0
      while j < n
        row = rows[j]
        i = 0
        while i < nt
          mesh.add_vertex(ox + row[i] * sins[i], oy - row[i] * coss[i], zs[j])
          i += 1
        end
        j += 1
      end
      bottom = mesh.add_vertex(ox, oy, zs[0])
      top = mesh.add_vertex(ox, oy, zs[n - 1])
      j = 0
      while j < n - 1
        row = first + j * nt
        i = 0
        while i < nt
          i2 = i + 1
          i2 = 0 if i2 == nt
          mesh.add_tri(row + i, row + i2, row + i2 + nt)
          mesh.add_tri(row + i, row + i2 + nt, row + i + nt)
          i += 1
        end
        j += 1
      end
      last = first + (n - 1) * nt
      i = 0
      while i < nt
        i2 = i + 1
        i2 = 0 if i2 == nt
        mesh.add_tri(bottom, first + i2, first + i)
        mesh.add_tri(top, last + i, last + i2)
        i += 1
      end
      mesh.finish_shell
      mesh
    end
  end
end
