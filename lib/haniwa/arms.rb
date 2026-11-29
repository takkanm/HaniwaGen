module Haniwa
  # 腕。本体とは別の閉じたソリッドで、両端か根元を本体にめり込ませる。
  # 実物の埴輪と同じく、細くて単純な棒にする。
  # サポートなしで印刷できるよう、本体の外に出る部分は水平から 50 度以上の傾きにする。
  #
  # 貯金箱 (bank = true) では本体が中空なので、根元の差し込みを浅くし、
  # 根元のまわりは本体の内側に肉を盛って受ける (Bank::Pads)。腕の形そのものは変えない。
  module Arms
    SLOPE = 1.19          # tan(50度)。横に 1 進む間に縦へ進む量
    BANK_MAX_RADIUS = 4.2 # 貯金箱での腕の太さ (半径) の上限 (内側の肉盛りを小さくする)

    def self.radius(profile, bank = false)
      ra = Haniwa.max2(0.16 * profile.r, 2.0)
      bank ? Haniwa.min2(ra, BANK_MAX_RADIUS) : ra
    end

    # 根元を体に差し込む深さ (腕の半径の何倍か)
    def self.root_depth(bank)
      bank ? 1.0 : 1.8
    end

    # style: "none" | "both" | "one" | "hips" | "chest"
    # floor は腕が下りてよい高さの下限 (貯金箱では、底のめねじに腕の根元が入らないようにする)
    def self.build(mesh, profile, style, nseg, bank = false, floor = 0.0)
      return mesh if style == "none"
      if style == "both"
        raised(mesh, profile, 1.0, nseg, bank)
        raised(mesh, profile, -1.0, nseg, bank)
      elsif style == "one"
        raised(mesh, profile, 1.0, nseg, bank)
        on_hip(mesh, profile, -1.0, nseg, bank, floor)
      elsif style == "hips"
        on_hip(mesh, profile, 1.0, nseg, bank, floor)
        on_hip(mesh, profile, -1.0, nseg, bank, floor)
      elsif style == "chest"
        on_chest(mesh, profile, 1.0, nseg, bank)
        on_chest(mesh, profile, -1.0, nseg, bank)
      end
      mesh
    end

    def self.constant(count, value)
      list = []
      i = 0
      while i < count
        list << value
        i += 1
      end
      list
    end

    # 上げた腕: 肩の中から斜め上へ出て、少し内へ傾きながら上に伸びる
    def self.raised(mesh, pf, side, nseg, bank)
      ra = radius(pf, bank)
      r = pf.r
      z0 = pf.z_sh - 3.3 * ra
      # 貯金箱の裾広がりでは、根元を腰のくびれより上に置く (くびれの所は太さが急に変わり、
      # 根元の切り口が外に出て下を向く)
      z0 = Haniwa.max2(z0, pf.z_waist + ra) if bank && pf.flared?
      x0 = surface(pf, z0, bank, ra) - root_depth(bank) * ra
      x1 = r + 0.45 * r + ra
      z1 = z0 + (x1 - x0) * SLOPE
      len = Haniwa.min2(0.18 * pf.h, 0.97 * pf.h - ra - z1)
      len = 0.5 * ra if len < 0.5 * ra
      x2 = x1 - 0.25 * len
      pts = Tube.chaikin([[side * x0, 0.0, z0], [side * x1, 0.0, z1], [side * x2, 0.0, z1 + len]], 3)
      radii = constant(pts.size, ra)
      # 先端を丸める
      tip = pts[pts.size - 1]
      j = 1
      while j <= 3
        a = HALF_PI * j / 4.0
        pts << [tip[0], tip[1], tip[2] + 0.9 * ra * Math.sin(a)]
        radii << ra * Math.cos(a)
        j += 1
      end
      Tube.sweep(mesh, side > 0 ? "arm_r" : "arm_l", pts, radii, nseg, [tip[0], tip[1], tip[2] + 0.9 * ra])
    end

    # 腰に当てた腕: 腰から斜め上に出て肘で折れ、肩に入る
    def self.on_hip(mesh, pf, side, nseg, bank, floor = 0.0)
      ra = radius(pf, bank)
      r = pf.r
      z_top = pf.z_sh - 0.8 * ra
      xin = surface(pf, z_top, bank, ra) - root_depth(bank) * ra
      xout = r + 0.4 * r + 0.5 * ra
      dz = (xout - xin) * SLOPE
      # 腰の根元が floor より下がるなら、肘を体に寄せて傾きを保ったまま短くする
      max_dz = (z_top - floor - ra) / 2.0
      if dz > max_dz
        dz = max_dz
        xout = xin + dz / SLOPE
      end
      z_low = z_top - 2.0 * dz
      # 腰の根元は、その高さの体の太さから差し込む (裾広がりでは腰の方が細い)
      x_low = bank ? surface(pf, z_low, bank, ra) - root_depth(bank) * ra : xin
      pts = Tube.chaikin([[side * x_low, 0.0, z_low], [side * xout, 0.0, z_top - dz], [side * xin, 0.0, z_top]], 3)
      Tube.sweep(mesh, side > 0 ? "arm_r" : "arm_l", pts, constant(pts.size, ra), nseg)
    end

    # 胸の前で合わせた腕: 肩から体の表面に沿って正面へ下りる
    def self.on_chest(mesh, pf, side, nseg, bank)
      ra = radius(pf, bank)
      phi_a = 0.85
      phi_b = 0.10
      z_top = pf.z_sh - 1.2 * ra
      # 体に 8 割埋まっているので、ここだけ傾きをゆるめて手を胸の高さに保つ
      drop = pf.r * (phi_a - phi_b) * 0.8
      # 貯金箱は胴が太くなり手が下がるので、裾広がりのふくらみより下に手が来ないようにする
      # (ふくらみの下は体が細く、手の下側が宙に浮く)。傾きは変えず、腕を前寄りから始めて短くする
      if bank && pf.flared?
        max_drop = z_top - 0.3 * ra - (pf.z_hem + 1.5 * ra)
        if drop > max_drop
          phi_a = phi_b + (phi_a - phi_b) * max_drop / drop
          drop = max_drop
        end
      end
      # 両端は貯金箱でも深く差し込む (浅いと端の切り口が下を向いて外に出る)。内側は肉盛りで受ける
      depth = 1.6 * ra
      pts = [polar(side, phi_a + 0.2, pf.radius(z_top) - depth, z_top + 0.3 * ra)]
      n = 8
      i = 0
      while i <= n
        t = i.to_f / n
        z = z_top - drop * t
        pts << polar(side, Haniwa.lerp(phi_a, phi_b, t), pf.radius(z) + 0.2 * ra, z)
        i += 1
      end
      z_end = z_top - drop - 0.3 * ra
      pts << polar(side, 0.03, pf.radius(z_end) - depth, z_end)
      pts = Tube.chaikin(pts, 1)
      Tube.sweep(mesh, side > 0 ? "arm_r" : "arm_l", pts, constant(pts.size, ra), nseg)
    end

    # 根元を差し込む基準の半径。貯金箱では、その高さの前後 (腕の太さぶん) でいちばん太い所。
    # 通常は肩の太さ (従来どおり)
    def self.surface(pf, z, bank, ra = 0.0)
      return pf.r unless bank
      Haniwa.max2(pf.radius(z), Haniwa.max2(pf.radius(z - ra), pf.radius(z + ra)))
    end

    def self.polar(side, phi, rad, z)
      [side * rad * Math.sin(phi), -rad * Math.cos(phi), z]
    end
  end
end
