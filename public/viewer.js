// 描画とファイル保存だけを受け持つ薄い JS。メッシュと STL のバイト列は Ruby が作る。
import * as THREE from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';

let renderer, scene, camera, controls, mesh, canvasEl;
// いま見せている範囲 (中心と大きさ)。貯金箱ではふたが横に並ぶので、全体が入るように合わせる
let view = null;
let framePending = false;

function requestRender() {
  if (framePending || !renderer) return;
  framePending = true;
  requestAnimationFrame(() => {
    framePending = false;
    renderer.render(scene, camera);
  });
}

function resize() {
  const w = canvasEl.clientWidth, h = canvasEl.clientHeight;
  if (w === 0 || h === 0) return;
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
  requestRender();
}

function concat(parts) {
  let n = 0;
  for (const p of parts) n += p.length;
  const out = new Uint8Array(n);
  let o = 0;
  for (const p of parts) { out.set(p, o); o += p.length; }
  return out;
}

function frame(v) {
  const s = v.size;
  controls.target.set(v.cx, v.cy, v.height / 2);
  camera.position.set(v.cx + s * 0.9, v.cy - s * 2.0, v.height / 2 + s * 0.5);
  controls.update();
}

function viewOf(geometry, height) {
  geometry.computeBoundingBox();
  const b = geometry.boundingBox;
  const w = b.max.x - b.min.x, d = b.max.y - b.min.y;
  return { cx: (b.min.x + b.max.x) / 2, cy: (b.min.y + b.max.y) / 2, height, size: Math.max(height, 1.05 * w, 1.05 * d) };
}

window.HaniwaJS = {
  initViewer(canvas) {
    canvasEl = canvas;
    renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
    renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
    scene = new THREE.Scene();
    camera = new THREE.PerspectiveCamera(35, 1, 1, 5000);
    camera.up.set(0, 0, 1); // 印刷時と同じく Z を上にする
    scene.add(new THREE.HemisphereLight(0xfff4e6, 0x8a7460, 1.6));
    const key = new THREE.DirectionalLight(0xffffff, 2.2);
    camera.add(key);
    key.position.set(-60, 80, 40);
    scene.add(camera);

    // 造形面 (Bambu A1 Mini: 180 x 180 mm)
    const bed = new THREE.Mesh(
      new THREE.PlaneGeometry(180, 180),
      new THREE.MeshBasicMaterial({ color: 0x8a7460, transparent: true, opacity: 0.12, side: THREE.DoubleSide })
    );
    scene.add(bed);
    const grid = new THREE.GridHelper(180, 18, 0x8a7460, 0x8a7460);
    grid.rotation.x = Math.PI / 2;
    grid.material.transparent = true;
    grid.material.opacity = 0.25;
    scene.add(grid);

    mesh = new THREE.Mesh(
      new THREE.BufferGeometry(),
      new THREE.MeshStandardMaterial({ color: 0xc9834f, roughness: 0.9, metalness: 0.0 })
    );
    scene.add(mesh);

    controls = new OrbitControls(camera, canvas);
    controls.enableDamping = false;
    controls.addEventListener('change', requestRender);
    new ResizeObserver(resize).observe(canvas);
    frame({ cx: 0, cy: 0, height: 80, size: 80 });
    resize();
  },

  // positions: float32 の小端バイト列、indices: uint32 の小端バイト列 (どちらも Uint8Array の配列)
  setMesh(posParts, idxParts, height) {
    const pos = concat(posParts);
    const idx = concat(idxParts);
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.BufferAttribute(new Float32Array(pos.buffer), 3));
    geometry.setIndex(new THREE.BufferAttribute(new Uint32Array(idx.buffer), 1));
    geometry.computeVertexNormals();
    mesh.geometry.dispose();
    mesh.geometry = geometry;
    const next = viewOf(geometry, height);
    if (view === null) {
      frame(next);
    } else if (Math.abs(next.size - view.size) > 0.5 || Math.abs(next.cx - view.cx) > 0.5 || Math.abs(next.cy - view.cy) > 0.5) {
      // 大きさや並びが変わっても、同じ向き・同じ見かけの大きさで見えるようにする
      const offset = camera.position.clone().sub(controls.target).multiplyScalar(next.size / view.size);
      controls.target.set(next.cx, next.cy, height / 2);
      camera.position.copy(controls.target).add(offset);
      controls.update();
    }
    view = next;
    // タブが裏にあると requestAnimationFrame が止まるので、ここではすぐ描く
    renderer.render(scene, camera);
    window.__haniwaMesh = { vertices: pos.length / 12, triangles: idx.length / 12, height };
  },

  resetView() {
    if (view) frame(view);
    requestRender();
  },

  // URL を共有する。共有シートがあれば開き、なければクリップボードにコピーする。
  // 結果は note (要素) に書く。クリックの処理中に呼ぶこと
  share(url, title, note) {
    const say = (text) => {
      note.textContent = text;
      clearTimeout(note._timer);
      note._timer = setTimeout(() => { note.textContent = ''; }, 4000);
    };
    const copy = () => {
      const done = () => say('URLをコピーしました');
      const manual = () => {
        // クリップボード API が使えないとき (http で開いた場合など)
        const input = document.createElement('input');
        input.value = url;
        document.body.appendChild(input);
        input.select();
        const ok = document.execCommand('copy');
        input.remove();
        ok ? done() : say('コピーできませんでした。アドレスバーの URL を使ってください');
      };
      if (navigator.clipboard && window.isSecureContext) {
        navigator.clipboard.writeText(url).then(done, manual);
      } else {
        manual();
      }
    };
    window.__haniwaShare = { url, title };
    if (navigator.share) {
      // 共有シートを閉じただけ (AbortError) なら何もしない。それ以外の失敗ではコピーに切り替える
      navigator.share({ title, url }).catch((error) => { if (error.name !== 'AbortError') copy(); });
    } else {
      copy();
    }
  },

  bytesFromArray(values) {
    return Uint8Array.from(values);
  },

  download(parts, filename) {
    const blob = new Blob(parts, { type: 'model/stl' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 10000);
    window.__haniwaDownload = { blob, filename, size: blob.size };
    return blob.size;
  }
};
