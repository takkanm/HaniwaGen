require_relative "test_helper"

# 貯金箱: 中空の本体、頭の後ろの投入口、ねじ式のふた
class BankTest < Minitest::Test
  B = Haniwa::Bank

  def variations
    list = [{}, Haniwa::Params.preset("dancer"), Haniwa::Params.preset("warrior"), Haniwa::Params.preset("miko")]
    %w[round mizura helmet shimada hat crown].each do |head|
      list << { "head" => head, "h" => 70, "g" => 0, "body" => "flared", "arms" => "both" }
      list << { "head" => head, "h" => 150, "g" => 100, "body" => "straight", "arms" => "hips" }
    end
    list << { "h" => 50, "arms" => "chest", "ana" => 1, "taga" => 3, "armor" => 1 }
    list << { "h" => 120, "g" => 30, "arms" => "one", "eye" => "round", "es" => 100, "mouth" => "open", "ms" => 100 }
    list.map { |p| Haniwa::Params.normalize(p.merge("bank" => 1)) }
  end

  def meshes
    @meshes ||= variations.map { |p| [p, Haniwa.build(p, "draft")] }
  end

  def plan(params)
    B::Plan.new(Haniwa::Builder.profile(params))
  end

  def test_watertight_with_lid_as_separate_shell
    meshes.each do |params, mesh|
      assert_equal 0, MeshCheck.edge_problems(mesh), params.to_s
      assert_equal 0, MeshCheck.degenerate_count(mesh), params.to_s
      names = mesh.shells.map(&:first)
      assert_equal "body", names.first
      assert_equal "lid", names.last
      mesh.shells.each do |name, start, count|
        assert_equal 0, MeshCheck.edge_problems(mesh, start, count), "#{name}: #{params}"
        assert_operator mesh.signed_volume(start, count), :>, 0.0, "#{name}: #{params}"
      end
    end
  end

def test_body_is_hollow
  params = Haniwa::Params.normalize("bank" => 1)
  pf = Haniwa::Builder.profile(params)
  mesh = Haniwa.build(params, "draft")
  _n, start, count = mesh.shells[0]
  # 外形の体積の半分より小さい (中実なら外形とほぼ同じになる)
  assert_operator mesh.signed_volume(start, count), :<, 0.5 * Haniwa::PI * pf.r**2 * pf.h
  lay = mesh.layout
  assert_operator lay["inner_rings"], :>, lay["rings"] / 2
end

  def test_height_and_bed
    meshes.each do |params, mesh|
      box = mesh.bbox
      assert_in_delta 0.0, box[2], 1.0e-9
      assert_in_delta params["h"], box[5], 1.0e-6, params.to_s
      assert_operator box[3] - box[0], :<=, 180.0, params.to_s
      assert_operator box[4] - box[1], :<=, 180.0, params.to_s
    end
  end

  def test_minimum_size_is_enforced
    params = Haniwa::Params.normalize("bank" => 1, "h" => 50, "g" => 0)
    assert_equal B::MIN_HEIGHT, params["h"]
    assert_operator Haniwa::Builder.body_radius(params), :>=, B.min_radius(0)
    thin = Haniwa::Params.normalize("h" => 150, "g" => 100, "bank" => 1)
    assert_in_delta 150 * 0.23, Haniwa::Builder.body_radius(thin), 1.0e-9
  end

  # 500 円玉が投入口から入り、首を通って底まで落ち、底から取り出せる
  def test_coin_path
    meshes.each do |params, mesh|
      pl = plan(params)
      pf = Haniwa::Builder.profile(params)
      assert_operator pl.z_s0, :>=, pf.z_nk, params.to_s
      assert_operator pl.z_s1, :>=, (pf.z_nk + pf.z_hd) / 2.0 - 1.0e-6, "外側の口は頭の後ろ: #{params}"
      assert_operator pl.window_min(pl.z_s0, pl.z_s1), :>=, B::R_SLOT, params.to_s
      assert_operator pl.z_s2, :<, pl.z_apex - B::SLOT_HEIGHT + 1.0e-6, params.to_s
      z = pl.z_t
      while z < pl.z_s0
        assert_operator pl.cavity(z), :>=, B::R_PASS, "z=#{z.round(1)}: #{params}"
        z += 0.5
      end
      assert_operator 2.0 * pl.r_crest, :>=, B::COIN_DIAMETER + 1.0, params.to_s

      # 投入口の幅 (空洞側の弦の長さ)
      lay = mesh.layout
      i0, i1, j0, _j1, _j2 = lay["slot"]
      a = mesh.vertex(lay["inner"] + j0 * lay["nt"] + i0)
      b = mesh.vertex(lay["inner"] + j0 * lay["nt"] + i1)
      assert_operator Math.hypot(a[0] - b[0], a[1] - b[1]), :>=, B::SLOT_WIDTH - 0.05, params.to_s
      assert_operator (a[1] + b[1]) / 2.0, :>, 0.0, "投入口は背中側: #{params}"
    end
  end

  # 外側と内側の間に、どこでも 0.8mm 以上の壁がある
  def test_wall_thickness
    meshes.each do |params, mesh|
      lay = mesh.layout
      nt = lay["nt"]
      thinnest = 1.0e9
      j = 0
      while j < lay["inner_rings"]
        i = 0
        while i < nt
          o = mesh.vertex(lay["outer"] + j * nt + i)
          n = mesh.vertex(lay["inner"] + j * nt + i)
          t = Math.hypot(o[0], o[1]) - Math.hypot(n[0], n[1])
          thinnest = t if t < thinnest
          i += 1
        end
        j += 1
      end
      assert_operator thinnest, :>=, 0.8, params.to_s
    end
  end

  # ふたを締めたとき、おねじとめねじがどこでも 0.3mm 以上離れている
  def test_thread_clearance
    params = Haniwa::Params.normalize("bank" => 1)
    pl = plan(params)
    gap = 1.0e9
    z = 0.0
    while z <= pl.lid_top
      k = 0
      while k < 360
        phi = Haniwa::TWO_PI * k / 360
        body = pl.inner_radius(pl.raw(z), phi, z)
        g = body - pl.lid_radius(phi, z)
        gap = g if g < gap
        k += 1
      end
      z += 0.05
    end
    assert_operator gap, :>=, B::CLEARANCE - 1.0e-6
    # ねじ山がちゃんとかみ合う深さがある
    assert_operator pl.lid_radius(0.0, pl.z_c + 2.0 * B::PITCH) - pl.r_crest, :<, 0.0
    max_lid = (0...360).map { |k| pl.lid_radius(Haniwa::TWO_PI * k / 360, pl.z_c + 5.0) }.max
    assert_operator max_lid, :>, pl.r_crest + 0.5
  end

  # 腕の根元が空洞に 1mm より深く突き出さない (硬貨が引っかからない)
  def test_arm_roots_stay_in_wall
    meshes.each do |params, mesh|
      next if params["arms"] == "none"
      pl = plan(params)
      worst = 0.0
      mesh.shells.each do |name, start, count|
        next unless name.start_with?("arm")
        (start...(start + count)).each do |t|
          mesh.triangle(t).each do |v|
            x, y, z = mesh.vertex(v)
            c = pl.cavity(z)
            depth = c - Math.hypot(x, y)
            worst = depth if depth > worst
          end
        end
      end
      assert_operator worst, :<=, 1.0, params.to_s
    end
  end

  # サポートなしで印刷できる: 45 度を超える下向きの面がごく少ない
  def test_printable_without_supports
    meshes.each do |params, mesh|
      body = mesh.shells[0]
      lid = mesh.shells[mesh.shells.size - 1]
      assert_operator MeshCheck.overhang_ratio(mesh, 46.0, body[1], body[2]), :<, 0.02, "本体: #{params}"
      assert_operator MeshCheck.overhang_ratio(mesh, 46.0, lid[1], lid[2]), :<, 0.002, "ふた: #{params}"
    end
  end

  # 最小の高さで、どの頭・胴・太さでも投入口を置ける
  def test_slot_fits_at_minimum_height
    Haniwa::Params.spec("head")[3].each do |head|
      %w[straight flared].each do |body|
        [0, 50, 100].each do |g|
          params = Haniwa::Params.normalize("head" => head, "body" => body, "g" => g, "bank" => 1, "h" => 50)
          assert_equal B::MIN_HEIGHT, params["h"]
          pl = plan(params)
          assert_operator pl.z_s2, :>, pl.z_s1, params.to_s
        end
      end
    end
  end

# 本体だけ・ふただけの STL は、並べた STL のそれぞれのシェルと同じ形
def test_body_and_lid_can_be_built_separately
  params = Haniwa::Params.normalize(Haniwa::Params.preset("dancer").merge("bank" => 1))
  all = Haniwa.build(params, "draft")
  body = Haniwa.build(params, "draft", "body")
  lid = Haniwa.build(params, "draft", "lid")
  assert_equal all.shells.map(&:first) - ["lid"], body.shells.map(&:first)
  assert_equal ["lid"], lid.shells.map(&:first)
  assert_equal all.triangle_count, body.triangle_count + lid.triangle_count
  [body, lid].each do |mesh|
    assert_equal 0, MeshCheck.edge_problems(mesh)
    assert_operator mesh.signed_volume, :>, 0.0
  end
  # ふたは原点を中心に、底を z = 0 に置く
  box = lid.bbox
  assert_in_delta 0.0, (box[0] + box[3]) / 2.0, 1.0e-6
  assert_in_delta 0.0, (box[1] + box[4]) / 2.0, 1.0e-6
  assert_in_delta 0.0, box[2], 1.0e-9
  assert_in_delta params["h"], body.bbox[5], 1.0e-6
  _n, start, count = all.shells.last
  assert_in_delta all.signed_volume(start, count), lid.signed_volume, 1.0e-3
  assert_raises(ArgumentError) { Haniwa.build(params.merge("bank" => 0), "draft", "lid") }
end

def test_part_filenames
  params = Haniwa::Params.normalize("bank" => 1)
  assert_match(/-bank-body\.stl\z/, Haniwa::Params.filename(params, "body"))
  assert_match(/-bank-lid\.stl\z/, Haniwa::Params.filename(params, "lid"))
  assert_equal Haniwa::Params.filename(params), Haniwa::Params.filename(params, "all")
end

  def test_filename_marks_bank
    assert_match(/-bank\.stl\z/, Haniwa::Params.filename(Haniwa::Params.normalize("bank" => 1)))
    refute_match(/bank/, Haniwa::Params.filename(Haniwa::Params.defaults))
  end

  def test_random_does_not_turn_on_bank
    30.times { |seed| assert_equal 0, Haniwa::Params.random(seed)["bank"] }
  end
end
