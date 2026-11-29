module Haniwa
  # 腕。本体とは別の閉じたソリッドで、両端か根元を本体にめり込ませる。
  # 実物の埴輪と同じく、細くて単純な棒にする。
  # サポートなしで印刷できるよう、本体の外に出る部分は水平から 50 度以上の傾きにする。
  #
  # 貯金箱 (bank = true) では本体が中空なので、根元を深く差し込むと空洞に突き出て
  # 硬貨が引っかかる。根元を壁の中で水平に曲げて、壁の厚さの内側に収める。
  module Arms
    SLOPE = 1.19      # tan(50度)。横に 1 進む間に縦へ進む量
    ROOT_IN = 2.2     # 貯金箱での根元の先の深さ (壁の厚さ 3mm の内側)
    BANK_MAX_RADIUS = 4.2 # 貯金箱での腕の太さ (半径) の上限

    def self.radius(profile, bank = false)
      ra = Haniwa.max2(0.16 * profile.r, 2.0)
      bank ? Haniwa.min2(ra, BANK_MAX_RADIUS) : ra
    end

    # 貯金箱で、根元が水平から 50 度に曲がる所の深さ。
    # 50 度の筒の内側の縁は中心より 0.77 * ra 深いので、太い腕ほど浅くする
    def self.root_turn(ra)
      Haniwa.min2(1.0, Bank::WALL + 0.7 - 0.77 * ra)
    end

    # style: "none" | "both" | "one" | "hips" | "chest"
    def self.build(mesh, profile, style, nseg, bank = false)
      return mesh if style == "none"
      if style == "both"
        raised(mesh, profile, 1.0, nseg, bank)
        raised(mesh, profile, -1.0, nseg, bank)
      elsif style == "one"
        raised(mesh, profile, 1.0, nseg, bank)
        on_hip(mesh, profile, -1.0, nseg, bank)
      elsif style == "hips"
        on_hip(mesh, profile, 1.0, nseg, bank)
        on_hip(mesh, profile, -1.0, nseg, bank)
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
      x0 = r - 1.8 * ra
      z0 = pf.z_sh - 3.3 * ra
      x1 = r + 0.45 * r + ra
      head = []
      if bank
        # 裾広がりのふくらみの上に根元を置かない (太さが急に変わり、壁の中に収まらない)
        z0 = Haniwa.max2(z0, pf.z_waist + ra) if pf.flared?
        xs = root_surface(pf, z0, ra)
        head << [side * (xs - ROOT_IN), 0.0, z0]
        x0 = xs - root_turn(ra)
      end
      z1 = z0 + (x1 - x0) * SLOPE
      len = Haniwa.min2(0.18 * pf.h, 0.97 * pf.h - ra - z1)
      len = 0.5 * ra if len < 0.5 * ra
      x2 = x1 - 0.25 * len
      pts = head + Tube.chaikin([[side * x0, 0.0, z0], [side * x1, 0.0, z1], [side * x2, 0.0, z1 + len]], 3)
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
    def self.on_hip(mesh, pf, side, nseg, bank)
      ra = radius(pf, bank)
      r = pf.r
      xin = r - 1.8 * ra
      xout = r + 0.4 * r + 0.5 * ra
      dz = (xout - xin) * SLOPE
      z_top = pf.z_sh - (bank ? 1.1 : 0.8) * ra
      unless bank
        pts = Tube.chaikin([[side * xin, 0.0, z_top - 2.0 * dz], [side * xout, 0.0, z_top - dz], [side * xin, 0.0, z_top]], 3)
        return Tube.sweep(mesh, side > 0 ? "arm_r" : "arm_l", pts, constant(pts.size, ra), nseg)
      end
      # 肩側の根元から逆にたどって、肘と腰側の根元の高さを決める
      xt = root_surface(pf, z_top, ra) - root_turn(ra)
      z_elbow = z_top - (xout - xt) * SLOPE
      z_bottom = z_elbow - (xout - (root_surface(pf, z_elbow, ra) - root_turn(ra))) * SLOPE
      xb = root_surface(pf, z_bottom, ra) - root_turn(ra)
      z_bottom = z_elbow - (xout - xb) * SLOPE
      pts = [[side * (root_surface(pf, z_bottom, ra) - ROOT_IN), 0.0, z_bottom]]
      pts += Tube.chaikin([[side * xb, 0.0, z_bottom], [side * xout, 0.0, z_elbow], [side * xt, 0.0, z_top]], 3)
      pts << [side * (root_surface(pf, z_top, ra) - ROOT_IN), 0.0, z_top]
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
      # 貯金箱では両端も表面の高さにとどめ、空洞に突き出さないようにする
      end_depth = bank ? -0.2 * ra : 1.6 * ra
      pts = [polar(side, 1.05, surface(pf, z_top, ra, bank) - end_depth, z_top + 0.3 * ra)]
      n = 8
      i = 0
      while i <= n
        t = i.to_f / n
        z = z_top - drop * t
        pts << polar(side, Haniwa.lerp(phi_a, phi_b, t), surface(pf, z, ra, bank) + 0.2 * ra, z)
        i += 1
      end
      z_end = z_top - drop - 0.3 * ra
      pts << polar(side, 0.03, surface(pf, z_end, ra, bank) - end_depth, z_end)
      pts = Tube.chaikin(pts, 1)
      Tube.sweep(mesh, side > 0 ? "arm_r" : "arm_l", pts, constant(pts.size, ra), nseg)
    end

    # 腕を沿わせる体の表面の半径。貯金箱では、腕の太さの範囲でいちばん外側に合わせる
    # (裾広がりの所で、腕の下側が壁の奥まで入り込まないように)
    def self.surface(pf, z, ra, bank)
      r = pf.radius(z)
      return r unless bank
      Haniwa.max2(r, Haniwa.max2(pf.radius(z - ra), pf.radius(z + ra)))
    end

    # 根元を差し込む深さの基準。腕の太さの範囲でいちばん太い所に合わせ、
    # どの高さでも根元が壁の内側 (空洞) まで届かないようにする
    def self.root_surface(pf, z, ra)
      Haniwa.max2(pf.radius(z), Haniwa.max2(pf.radius(z - ra), pf.radius(z + ra)))
    end

    def self.polar(side, phi, rad, z)
      [side * rad * Math.sin(phi), -rad * Math.cos(phi), z]
    end
  end
end
