module Haniwa
  # 貯金箱。本体を中空にし、頭の後ろに 500 円玉の投入口、底にねじ式のふたを付ける。
  #
  # - 中の空洞は、外側の輪郭を WALL だけ内側にずらした回転体。天井は 45 度の円すいにして
  #   サポートなしで印刷できるようにする (下から見て、空洞が上に向かって 45 度より速く細くならない)。
  # - 投入口は背中から頭の後ろにかけての縦のスリット。壁をまっすぐ (水平・放射方向に) 抜く。
  #   500 円玉は立てて差し込み、そのまま縁から首を通って下に落ちる。
  #   スリットの上端は 50 度の山形にとがらせ、水平な天井をなくす (幅 3mm でも水平だと
  #   スライサーの自動サポートが付く)。これでサポートなしで印刷できる。
  #   (横長の穴は、曲面の壁では上の縁が宙に浮いた細い帯から積まれてしまい、サポートが要る)
  # - 底は開いていて、内側にめねじを切る。ふたは台座を兼ねた円盤で、おねじの栓が付く。
  #   ふたは本体の横に並べて、同じ STL に入れる (1 回の印刷で両方できる)。
  module Bank
    COIN_DIAMETER = 26.5 # 500 円玉の直径 (mm)
    WALL = 3.0           # 壁の厚さ
    INDENT_MAX = 1.6     # 目・口などのくぼみの深さの上限 (壁を突き抜けないように)
    COIN_THICKNESS = 1.8 # 500 円玉の厚さ
    SLOT_GAP = 3.0       # 投入口の幅 (空洞側で測る。印刷で穴は少し細るので余裕をとる)
    SLOT_LENGTH = 30.0   # 投入口の縦の長さ
    SLOT_GABLE = 1.2     # 投入口の上端をとがらせる傾き (横 1mm あたりの高さ。1.0 で 45 度)
    R_SLOT = 14.5        # 投入口の高さでの空洞の半径の下限 (差し込んだ硬貨が中に収まる)
    R_PASS = 14.0        # 投入口から底までの空洞の半径の下限 (硬貨が通る)
    ARM_FLOOR = 8.0      # 腕の根元を、めねじの上端からこれだけ上に保つ (内側の肉盛りがめねじに届かない)
    # 空洞が上に向かって細くなるときの、高さ 1mm あたりの半径の減り (1.0 で 45 度)
    CEIL_SLOPE = 1.0
    MIN_HEIGHT = 80      # 投入口の上端を頭の後ろに届かせるための高さの下限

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

      # z_s0..z_s1 は投入口の下端と上端
      attr_reader :pf, :r_out0, :r_root, :r_crest, :r_open, :z_c, :z_t, :z_apex, :z_s0, :z_s1, :lid_r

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

      # 投入口は、空洞が硬貨を収められる広さのうち、いちばん高い所に置く。
      # 上端は帽子・冑・冠・髷のふちより下 (ふちや空洞の天井と重ならないように)、
      # かつ頭の後ろ (冑が頭をほとんど覆うときは、そのふちのすぐ下のうなじ) に届くこと。
      # 下端はめねじより上
      def find_slot
        limit = @pf.face_hi - 1.0
        reach = Haniwa.min2(@pf.z_hd, limit) - STEP
        k = ((limit < @z_apex ? limit : @z_apex) / STEP).floor
        k = @table.size - 1 if k > @table.size - 1
        while k >= 0
          top = k * STEP
          bottom = top - SLOT_LENGTH
          break if bottom < @z_t + 2.0 || top < reach
          if window_min(bottom, top) >= R_SLOT
            @z_s1 = top
            @z_s0 = bottom
            return
          end
          k -= 1
        end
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

      # 本体の輪 (リング) を置く高さに足す値
      def extra_zs(dz)
        list = [@z_c, @z_t, @z_s0, @z_s1]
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

    # 高さの一覧に特別な高さを差し込む。近すぎる既存の高さと、lo..hi の間の高さは捨てる
    def self.merge_zs(zs, extra, lo = nil, hi = nil)
      out = []
      zs.each do |z|
        near = !lo.nil? && z > lo + 0.01 && z < hi - 0.01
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

  module Bank
    # 試し印刷用の筒。埴輪と同じ投入口・空洞・ねじ・ふたを、いちばん細い貯金箱の太さで作る。
    # 硬貨が入るか、サポートなしで出るか、ふたが締まるかを短い時間で確かめられる
    class TestProfile
      RADIUS = 21.0
      HEIGHT = 62.0 # 投入口 (30mm) と、その上の 45 度の天井が入る高さ

      attr_reader :h, :r, :z_sh, :z_nk, :z_hd, :face_hi

      def initialize
        @h = HEIGHT
        @r = RADIUS
        @z_sh = @h
        @z_nk = 0.0
        @z_hd = 0.0
        @face_hi = @h
      end

      def radius(z)
        @r
      end

      def ring_zs(dz)
        n = (@h / dz).ceil
        zs = []
        i = 0
        while i <= n
          zs << @h * i / n
          i += 1
        end
        zs
      end
    end

    def self.test_mesh(quality = "export")
      q = Builder::QUALITY[quality] || Builder::QUALITY["export"]
      pf = TestProfile.new
      plan = Plan.new(pf)
      mesh = Mesh.new
      dz = pf.h / q[1] * 0.6
      Body.build(mesh, pf, [], q[0], dz, 0.0, 64, plan)
      add_lid(mesh, plan, q[0], dz)
    end
  end

  module Bank
    # 腕の根元を受ける、本体の内側の肉盛り。
    # 腕の頂点のうち空洞に近いものを集め、そのまわりの空洞の半径を小さくする。
    # 肉盛りの下側は 45 度の斜面にするので、サポートなしで印刷できる
    class Pads
      MARGIN = 1.2    # 腕の頂点と空洞の間に残す壁の厚さ (頂点の間でも壁が残るよう多めにとる)
      UP = 1.5        # 肉盛りの上側のゆるみ (上へ 1mm 離れるごとに広がる量)
      BIN_PHI = 0.03  # 点をまとめる角度の幅 (rad)
      BIN_Z = 0.5     # 点をまとめる高さの幅 (mm)
      REACH = 12.0    # 1 つの点が空洞に影響する高さの範囲 (下側)

      attr_reader :points

      def initialize(arms, pf, plan)
        bins = {}
        n = arms.vertex_count
        v = 0
        while v < n
          p = arms.vertex(v)
          z = p[2]
          rho = Math.sqrt(p[0] * p[0] + p[1] * p[1])
          lim = rho - MARGIN
          if z > plan.z_t && lim < pf.radius(z) - WALL
            phi = Math.atan2(p[0], -p[1])
            key = ((phi / BIN_PHI).round + 1000) * 10000 + (z / BIN_Z).round
            old = bins[key]
            bins[key] = [phi, z, lim] if old.nil? || lim < old[2]
          end
          v += 1
        end
        @points = bins.values
      end

      # 高さ z の輪に影響しうる点
      def near(z)
        list = []
        @points.each do |pt|
          list << pt if pt[1] - z <= REACH && z - pt[1] <= REACH / UP
        end
        list
      end

      # 1 つの輪の半径の表 radii を、肉盛りのぶん小さくする。
      # 点ごとに影響の届く角度の範囲だけを見るので、輪全体を点の数だけ回すより速い
      def apply(radii, z, nt)
        step = TWO_PI / nt
        near(z).each do |pt|
          dz = pt[1] - z
          base = pt[2] + (dz > 0.0 ? dz : -UP * dz)
          i_c = (pt[0] / step).round
          # 中心から左右へ、上限が今の半径を超えるまで広げる
          [1, -1].each do |dir|
            k = dir > 0 ? 0 : 1
            while k <= nt / 2
              idx = (i_c + dir * k) % nt
              r = radii[idx]
              v = base + Haniwa.wrap(step * idx - pt[0]).abs * r
              break if v >= r
              radii[idx] = v
              k += 1
            end
          end
        end
        radii
      end

      # 角度 phi・高さ z・半径 rho の内側の頂点に許される半径の上限 (r 以下)。
      # 横へ 1mm 離れるごとに 1mm、下へ 1mm 離れるごとに 1mm (45 度)、上へは UP ずつゆるむ
      def limit(pts, phi, z, rho, r)
        best = r
        pts.each do |pt|
          d = Haniwa.wrap(phi - pt[0]).abs * rho
          dz = pt[1] - z
          v = pt[2] + d + (dz > 0.0 ? dz : -UP * dz)
          best = v if v < best
        end
        best
      end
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
