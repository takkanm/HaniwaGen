module Haniwa
  # 頭と胴。半径マップ r(phi, z) から閉じたメッシュを 1 枚作る。
  # 正面は -Y、上は +Z。底は z = 0 の平面。
  #
  # 貯金箱 (bank に Bank::Plan を渡す) のときは、外側と同じ高さ・同じ角度で内側の面も作り、
  # 底は輪 (ドーナツ形) でつなぐ。投入口は、外側と内側の同じ範囲の四角を抜いて、
  # その縁どうしを壁でつないだトンネルにする。どちらもブーリアン演算なしで水密になる。
  # 投入口の上端の輪の頂点は、中央を残して両脇を下げ、山形にする (つながり方は変えない)。
  # 持ち上げると、すぐ上の空洞の 45 度の天井を押しつぶしてしまうので下げる。
  module Body
    # hake_amp > 0 のとき、肩より下に縦のハケ目 (細い筋) を hake_n 本入れる
    # pads は貯金箱の腕の根元を受ける内側の肉盛り (Bank::Pads)
    def self.build(mesh, profile, features, nt, dz, hake_amp = 0.0, hake_n = 64, bank = nil, pads = nil)
      mesh.begin_shell("body")
      zs = profile.ring_zs(dz)
      slot = nil
      if bank
        # 投入口の上端の山の高さぶん、下の輪まで間をあける
        room = gable_room(bank, profile, nt)
        zs = Bank.merge_zs(zs, bank.extra_zs(dz) + [bank.z_s1 - room], bank.z_s1 - room, bank.z_s1)
        inner_base = inner_bases(bank, zs)
        slot = slot_cells(bank, zs, nt, inner_base[0])
      end
      sins = []
      coss = []
      phis = []
      hake = []
      hake_top = profile.z_sh
      hake_fade = 0.04 * profile.h
      i = 0
      while i < nt
        phi = TWO_PI * i / nt
        phis << phi
        sins << Math.sin(phi)
        coss << Math.cos(phi)
        hake << -hake_amp * 0.5 * (1.0 - Math.cos(hake_n * phi))
        i += 1
      end

      first = mesh.vertex_count
      nf = features.size
      j = 0
      nrings = zs.size
      while j < nrings
        z = zs[j]
        base = profile.radius(z)
        active = []
        k = 0
        while k < nf
          f = features[k]
          active << f if z > f.z0 && z < f.z1
          k += 1
        end
        na = active.size
        hk = 0.0
        hk = Haniwa.clamp((hake_top - z) / hake_fade, 0.0, 1.0) if hake_amp > 0.0 && z < hake_top
        i = 0
        while i < nt
          r = base
          r += hake[i] * hk if hk > 0.0
          if na > 0
            phi = phis[i]
            k = 0
            while k < na
              r += active[k].delta(phi, z, base)
              k += 1
            end
            r = 0.3 if r < 0.3
          end
          mesh.add_vertex(r * sins[i], -r * coss[i], z + gable(slot, i, j, r, phis[i], nt, room))
          i += 1
        end
        j += 1
      end
      top = mesh.add_vertex(0.0, 0.0, profile.h)

      if bank
        first_inner = mesh.vertex_count
        ninner = inner_base[1]
        add_inner_rings(mesh, bank, zs, nt, phis, sins, coss, inner_base[0], ninner, slot, room, pads)
      end

      # 外側
      j = 0
      while j < nrings - 1
        row = first + j * nt
        i = 0
        while i < nt
          unless in_slot(slot, i, j)
            i2 = i + 1
            i2 = 0 if i2 == nt
            a = row + i
            b = row + i2
            mesh.add_tri(a, b, b + nt)
            mesh.add_tri(a, b + nt, a + nt)
          end
          i += 1
        end
        j += 1
      end
      last = first + (nrings - 1) * nt
      i = 0
      while i < nt
        i2 = i + 1
        i2 = 0 if i2 == nt
        mesh.add_tri(top, last + i, last + i2)
        i += 1
      end

      if bank
        close_hollow(mesh, first, first_inner, ninner, nt, slot, bank)
        mesh.layout = { "nt" => nt, "outer" => first, "rings" => nrings, "inner" => first_inner,
                        "inner_rings" => ninner, "slot" => slot, "zs" => zs }
      else
        bottom = mesh.add_vertex(0.0, 0.0, 0.0)
        i = 0
        while i < nt
          i2 = i + 1
          i2 = 0 if i2 == nt
          mesh.add_tri(bottom, first + i2, first + i)
          i += 1
        end
      end
      mesh.finish_shell
      mesh
    end

    # 内側の輪の半径 (めねじの山を除く) と輪の数。
    # 上から下へ、空洞が 45 度より速く細くならないように半径を決める
    def self.inner_bases(bank, zs)
      base = []
      j = 0
      while j < zs.size
        base << bank.raw(zs[j])
        j += 1
      end
      prev_z = bank.z_apex
      prev_r = 0.0
      j = zs.size - 1
      while j >= 0
        z = zs[j]
        if z < bank.z_apex
          base[j] = Haniwa.min2(base[j], prev_r + (prev_z - z) * Bank::CEIL_SLOPE)
          prev_z = z
          prev_r = base[j]
        end
        j -= 1
      end
      n = 0
      n += 1 while n < zs.size && zs[n] < bank.z_apex - 0.3 && base[n] >= 0.3
      [base, n]
    end

    # 内側の輪の頂点を足す。めねじの山、腕の根元の肉盛り、投入口の上端の山形をここで付ける
    def self.add_inner_rings(mesh, bank, zs, nt, phis, sins, coss, base, n, slot, room, pads = nil)
      j = 0
      while j < n
        z = zs[j]
        radii = []
        i = 0
        while i < nt
          radii << bank.inner_radius(base[j], phis[i], z)
          i += 1
        end
        pads.apply(radii, z, nt) if pads && z > bank.z_t
        i = 0
        while i < nt
          r = radii[i]
          mesh.add_vertex(r * sins[i], -r * coss[i], z + gable(slot, i, j, r, phis[i], nt, room))
          i += 1
        end
        j += 1
      end
    end

    # 投入口の上端をとがらせるための山の高さの上限 (下の輪までの間隔)
    def self.gable_room(bank, profile, nt)
      half = Math.asin(Bank::SLOT_GAP / 2.0 / bank.window_min(bank.z_s0, bank.z_s1)) + TWO_PI / nt
      r = profile.radius(bank.z_s1) + 3.0
      Bank::SLOT_GABLE * r * Math.sin(half) + 0.4
    end

    # 投入口の上端の輪の頂点を下げる高さ (負の値)。中央からの横の距離に SLOT_GABLE を掛けるので、
    # 上端は中央がとがった山形 (両側が 50 度の斜面) になる
    def self.gable(slot, i, j, r, phi, nt, room)
      return 0.0 if slot.nil? || j != slot[3] || i < slot[0] || i > slot[1]
      off = r * Math.sin((phi - PI).abs)
      -Haniwa.min2(Bank::SLOT_GABLE * off, room - 0.3)
    end

    # 投入口の範囲 [i0, i1, j0, j1]。背中側 (phi = PI) を中心にした細い縦長のマスを、
    # 外側と空洞側の同じ範囲で抜く
    def self.slot_cells(bank, zs, nt, base)
      j0 = zs.index(bank.z_s0)
      j1 = zs.index(bank.z_s1)
      rin = base[j0]
      j = j0
      while j <= j1
    rin = base[j] if base[j] < rin
    j += 1
      end
      step = TWO_PI / nt
      k = (Math.asin(Bank::SLOT_GAP / 2.0 / rin) / step).ceil
      k = 1 if k < 1
      [nt / 2 - k, nt / 2 + k, j0, j1]
    end

    def self.in_slot(slot, i, j)
      return false if slot.nil?
      i >= slot[0] && i < slot[1] && j >= slot[2] && j < slot[3]
    end

    # 内側の面 (向きは空洞側)、底の輪、空洞の天井、投入口のトンネルを張る
    def self.close_hollow(mesh, outer, inner, ninner, nt, slot, bank)
      j = 0
      while j < ninner - 1
        row = inner + j * nt
        i = 0
        while i < nt
          unless in_slot(slot, i, j)
            i2 = i + 1
            i2 = 0 if i2 == nt
            a = row + i
            b = row + i2
            mesh.add_tri(a, b + nt, b)
            mesh.add_tri(a, a + nt, b + nt)
          end
          i += 1
        end
        j += 1
      end

      apex = mesh.add_vertex(0.0, 0.0, bank.z_apex)
      last = inner + (ninner - 1) * nt
      i = 0
      while i < nt
        i2 = i + 1
        i2 = 0 if i2 == nt
        mesh.add_tri(apex, last + i2, last + i)
        # 底の輪 (外側の輪 0 と内側の輪 0 をつなぐ)
        mesh.add_tri(outer + i2, outer + i, inner + i)
        mesh.add_tri(outer + i2, inner + i, inner + i2)
        i += 1
      end

      # 投入口。外側と空洞側の同じ (i, j) の頂点を、放射方向のまっすぐな壁でつなぐ
      return if slot.nil?
      i0 = slot[0]
      i1 = slot[1]
      j0 = slot[2]
      j1 = slot[3]
      # 下の面と上の面
      i = i0
      while i < i1
        o = outer + j0 * nt + i
        n = inner + j0 * nt + i
        mesh.add_tri(o, o + 1, n + 1)
        mesh.add_tri(o, n + 1, n)
        o = outer + j1 * nt + i
        n = inner + j1 * nt + i
        mesh.add_tri(o + 1, o, n)
        mesh.add_tri(o + 1, n, n + 1)
        i += 1
      end
      # 左右の面
      j = j0
      while j < j1
        o = outer + j * nt + i0
        n = inner + j * nt + i0
        mesh.add_tri(o + nt, o, n)
        mesh.add_tri(o + nt, n, n + nt)
        o = outer + j * nt + i1
        n = inner + j * nt + i1
        mesh.add_tri(o, o + nt, n + nt)
        mesh.add_tri(o, n + nt, n)
        j += 1
      end
    end
  end
end
