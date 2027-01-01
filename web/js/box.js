// The ballot box: clear plastic, a sealed lid, and one folded paper in it for
// every vote. The number of papers is the real number, so the box is the chart.

import * as THREE from '../vendor/three/three.module.min.js';
import { RoomEnvironment } from '../vendor/three/RoomEnvironment.js';

const PAPER = [0xf3a9bb, 0xf3d552, 0x9fcaf0, 0xafdc97, 0xf5b678];
const SIZE = { w: 1.5, h: 1.6, d: 1.1, wall: 0.045, corner: 0.16 };
const LID = { h: 0.12, over: 0.06 };
const TALL = SIZE.h + LID.h;
export const WALL = { white: 0xeef2ec, green: 0x2f7a6b, stripe: 0x1c4a41, under: 0x245e53, line: 1.02 };

function seeded(seed) {
  return () => {
    seed = (seed * 1664525 + 1013904223) >>> 0;
    return seed / 4294967296;
  };
}

function rounded(w, d, r) {
  const shape = new THREE.Shape();
  const x = -w / 2, y = -d / 2;
  shape.moveTo(x + r, y).lineTo(x + w - r, y).absarc(x + w - r, y + r, r, -Math.PI / 2, 0);
  shape.lineTo(x + w, y + d - r).absarc(x + w - r, y + d - r, r, 0, Math.PI / 2);
  shape.lineTo(x + r, y + d).absarc(x + r, y + d - r, r, Math.PI / 2, Math.PI);
  shape.lineTo(x, y + r).absarc(x + r, y + r, r, Math.PI, Math.PI * 1.5);
  return shape;
}

function slab(shape, height, bevel = 0.012) {
  const geometry = new THREE.ExtrudeGeometry(shape, {
    depth: height - bevel * 2, bevelEnabled: bevel > 0, bevelSize: bevel, bevelThickness: bevel, bevelSegments: 3, curveSegments: 10,
  });
  geometry.rotateX(-Math.PI / 2).translate(0, bevel, 0);
  return geometry;
}

// A paper folded once, springing open a little.
function foldedPaper() {
  const w = 0.4, d = 0.27, t = 0.007;
  const under = new THREE.BoxGeometry(w, t, d).toNonIndexed();
  const over = new THREE.BoxGeometry(w, t, d).toNonIndexed();
  over.translate(0, 0, d / 2).rotateX(-0.11).translate(0, t + 0.004, -d / 2);
  const merged = new THREE.BufferGeometry();
  for (const name of ['position', 'normal']) {
    merged.setAttribute(name, new THREE.Float32BufferAttribute([...under.attributes[name].array, ...over.attributes[name].array], 3));
  }
  return merged;
}

// Where each paper comes to rest. The floor of the box is a grid of heights; a
// paper lands on the highest thing under it and leans on what its edges touch.
function pile(count) {
  const random = seeded(20260205);
  const w = SIZE.w - SIZE.wall * 2 - 0.04, d = SIZE.d - SIZE.wall * 2 - 0.04;
  const nx = 30, nz = 22;
  const height = new Float32Array(nx * nz);
  const at = (x, z) => {
    const i = Math.min(nx - 1, Math.max(0, Math.round((x / w + 0.5) * (nx - 1))));
    const j = Math.min(nz - 1, Math.max(0, Math.round((z / d + 0.5) * (nz - 1))));
    return j * nx + i;
  };
  const rests = [];
  for (let n = 0; n < count; n++) {
    let best = null;
    for (let attempt = 0; attempt < 7; attempt++) { // papers slide into low places
      const yaw = random() * Math.PI;
      const c = Math.cos(yaw), s = Math.sin(yaw);
      const reachX = Math.abs(c) * 0.2 + Math.abs(s) * 0.135, reachZ = Math.abs(s) * 0.2 + Math.abs(c) * 0.135;
      const x = (random() - 0.5) * (w - reachX * 2), z = (random() - 0.5) * (d - reachZ * 2);
      const cells = [];
      for (let a = -1; a <= 1; a += 0.25) {
        for (let b = -1; b <= 1; b += 0.33) cells.push([a, b, at(x + a * 0.2 * c + b * 0.135 * s, z - a * 0.2 * s + b * 0.135 * c)]);
      }
      const levels = cells.map(([, , k]) => height[k]).sort((p, q) => p - q);
      const y = levels[Math.floor(levels.length * 0.72)];
      if (!best || y < best.y) best = { x, y, z, yaw, cells };
    }
    const side = (pick) => {
      const some = best.cells.filter(pick);
      return some.reduce((sum, [, , k]) => sum + height[k], 0) / some.length;
    };
    const roll = THREE.MathUtils.clamp((side(([a]) => a > 0.4) - side(([a]) => a < -0.4)) / 0.3, -0.5, 0.5);
    const pitch = THREE.MathUtils.clamp((side(([, b]) => b < -0.4) - side(([, b]) => b > 0.4)) / 0.2, -0.5, 0.5);
    for (const [, , k] of best.cells) height[k] = Math.max(height[k], best.y) * 0.25 + (best.y + 0.034) * 0.75;
    rests.push({
      position: new THREE.Vector3(best.x, best.y + 0.03 + SIZE.wall, best.z),
      turn: new THREE.Quaternion().setFromEuler(new THREE.Euler(pitch * 0.8, best.yaw, roll * 0.8, 'YXZ')),
    });
  }
  return rests;
}

// Long streaks, so the table reads as planks and not as a brown stripe
function grain() {
  const canvas = document.createElement('canvas');
  canvas.width = 1024;
  canvas.height = 256;
  const g = canvas.getContext('2d');
  const random = seeded(7);
  for (let plank = 0; plank < 4; plank++) {
    g.fillStyle = ['#8f6444', '#86593a', '#946a49', '#895e3f'][plank];
    g.fillRect(0, plank * 64, 1024, 64);
    for (let i = 0; i < 46; i++) {
      g.strokeStyle = `rgba(${random() > 0.5 ? '58,34,18' : '196,152,112'},${0.05 + random() * 0.13})`;
      g.lineWidth = 0.6 + random() * 1.8;
      const y = plank * 64 + random() * 64, sway = (random() - 0.5) * 9;
      g.beginPath();
      g.moveTo(-10, y);
      g.bezierCurveTo(300, y + sway, 700, y - sway, 1034, y);
      g.stroke();
    }
    g.fillStyle = 'rgba(40,22,12,.5)';
    g.fillRect(0, plank * 64, 1024, 1.5);
  }
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.wrapS = THREE.RepeatWrapping;
  texture.repeat.set(9, 1);
  texture.anisotropy = 8;
  return texture;
}

// The soft dark line where the box meets the table
function contact() {
  const canvas = document.createElement('canvas');
  canvas.width = canvas.height = 128;
  const g = canvas.getContext('2d');
  const fade = g.createRadialGradient(64, 64, 20, 64, 64, 64);
  fade.addColorStop(0, 'rgba(26,12,4,.62)');
  fade.addColorStop(0.62, 'rgba(26,12,4,.34)');
  fade.addColorStop(1, 'rgba(26,12,4,0)');
  g.fillStyle = fade;
  g.fillRect(0, 0, 128, 128);
  const shade = new THREE.Mesh(new THREE.PlaneGeometry(2.3, 1.9),
    new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(canvas), transparent: true, depthWrite: false }));
  shade.rotation.x = -Math.PI / 2;
  shade.position.y = 0.002;
  return shade;
}

function label(text) {
  const canvas = document.createElement('canvas');
  canvas.width = 640;
  canvas.height = 300;
  const g = canvas.getContext('2d');
  g.fillStyle = '#fff';
  g.fillRect(0, 0, 640, 300);
  g.strokeStyle = '#1d2327';
  g.lineWidth = 6;
  g.strokeRect(16, 16, 608, 268);
  g.fillStyle = '#1d2327';
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  let size = 92;
  do g.font = `800 ${(size -= 4)}px Besley, Georgia, serif`; while (g.measureText(text).width > 560);
  g.fillText(text, 320, 116);
  g.font = '600 42px "Libre Franklin", sans-serif';
  g.fillText('Ballot box', 320, 212);
  const texture = new THREE.CanvasTexture(canvas);
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 8;
  return texture;
}

export function createBox(canvas, { title = 'Student council', votes = 0, papers = 3, still = false } = {}) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, powerPreference: 'low-power' });
  renderer.toneMapping = THREE.NeutralToneMapping;
  renderer.toneMappingExposure = 1.05;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;

  const scene = new THREE.Scene();
  const room = new THREE.PMREMGenerator(renderer);
  scene.environment = room.fromScene(new RoomEnvironment(), 0.03).texture;
  scene.environmentIntensity = 0.75;
  const camera = new THREE.PerspectiveCamera(24, 1, 0.1, 60);

  const sun = new THREE.DirectionalLight(0xfffaf0, 2.1);
  sun.position.set(-2.4, 4.6, 3.4);
  sun.castShadow = true;
  sun.shadow.mapSize.set(1024, 1024);
  sun.shadow.radius = 5;
  sun.shadow.normalBias = 0.02;
  Object.assign(sun.shadow.camera, { left: -2, right: 2, top: 2.4, bottom: -1.4, near: 1, far: 11 });
  scene.add(sun);

  // A classroom: whitewash above, glossy green paint below, a wooden table
  const flat = (color) => new THREE.MeshBasicMaterial({ color, toneMapped: false });
  const wall = new THREE.Mesh(new THREE.PlaneGeometry(90, 24), flat(WALL.white));
  wall.position.set(0, 12 + WALL.line, -1.7);
  const paint = new THREE.Mesh(new THREE.PlaneGeometry(90, 12), flat(WALL.green));
  paint.position.set(0, WALL.line - 6, -1.7);
  const stripe = new THREE.Mesh(new THREE.PlaneGeometry(90, 0.035), flat(WALL.stripe));
  stripe.position.set(0, WALL.line, -1.69);
  const table = new THREE.Mesh(new THREE.BoxGeometry(60, 0.12, 2.5),
    new THREE.MeshStandardMaterial({ map: grain(), roughness: 0.7, envMapIntensity: 0.45 }));
  table.position.set(0, -0.06, -0.05);
  table.receiveShadow = true;
  const under = new THREE.Mesh(new THREE.PlaneGeometry(90, 6), flat(WALL.under));
  under.position.set(0, -3.12, 1.16);
  scene.add(wall, paint, stripe, table, under, contact());

  const box = new THREE.Group();
  scene.add(box);

  // The walls: a ring with an outside and an inside, clear and a little cloudy
  const outside = rounded(SIZE.w, SIZE.d, SIZE.corner);
  outside.holes.push(rounded(SIZE.w - SIZE.wall * 2, SIZE.d - SIZE.wall * 2, SIZE.corner - SIZE.wall));
  const plastic = new THREE.MeshPhysicalMaterial({
    color: 0xf4fbff, roughness: 0.16, transmission: 1, thickness: 0.05, ior: 1.3, specularIntensity: 0.9,
    attenuationColor: new THREE.Color(0xcfe6ee), attenuationDistance: 0.9, envMapIntensity: 1.1,
    emissive: 0xffffff, emissiveIntensity: 0.09,
  });
  const walls = new THREE.Mesh(slab(outside, SIZE.h, 0.008), plastic);
  box.add(walls);
  const floor = new THREE.Mesh(slab(rounded(SIZE.w - 0.02, SIZE.d - 0.02, SIZE.corner), SIZE.wall, 0.006),
    new THREE.MeshStandardMaterial({ color: 0xdfe9ea, roughness: 0.5 }));
  floor.receiveShadow = true;
  box.add(floor);

  // The lid, with a slot
  const top = rounded(SIZE.w + LID.over * 2, SIZE.d + LID.over * 2, SIZE.corner + LID.over);
  const slot = new THREE.Path();
  slot.moveTo(-0.3, -0.045).lineTo(0.3, -0.045).lineTo(0.3, 0.045).lineTo(-0.3, 0.045).closePath();
  top.holes.push(slot);
  const lid = new THREE.Mesh(slab(top, LID.h, 0.022), new THREE.MeshStandardMaterial({ color: 0x4a1f9e, roughness: 0.34, envMapIntensity: 0.9 }));
  lid.position.y = SIZE.h - 0.02;
  lid.castShadow = true;
  box.add(lid);
  const dark = new THREE.Mesh(new THREE.BoxGeometry(0.62, 0.01, 0.11), new THREE.MeshBasicMaterial({ color: 0x150a30 }));
  dark.position.y = SIZE.h + LID.h - 0.045;
  box.add(dark);

  // Numbered seals on the corners: breaking one shows
  const red = new THREE.MeshStandardMaterial({ color: 0xd83a2e, roughness: 0.4 });
  for (const side of [-1, 1]) {
    const loop = new THREE.Mesh(new THREE.TorusGeometry(0.05, 0.011, 10, 24), red);
    loop.position.set(side * 0.56, SIZE.h + 0.005, SIZE.d / 2 + LID.over + 0.012);
    loop.rotation.set(0.15, 0.35 * side, 0);
    const tag = new THREE.Mesh(new THREE.BoxGeometry(0.1, 0.17, 0.014), red);
    tag.position.set(side * 0.56, SIZE.h - 0.13, SIZE.d / 2 + LID.over + 0.018);
    tag.rotation.z = side * -0.12;
    tag.castShadow = true;
    box.add(loop, tag);
  }

  const sticker = new THREE.Mesh(new THREE.PlaneGeometry(0.84, 0.394), new THREE.MeshStandardMaterial({ roughness: 0.8 }));
  sticker.position.set(0, 1.12, SIZE.d / 2 + 0.01);
  sticker.material.map = label(title);
  box.add(sticker);

  // The papers
  const room_ = 420;
  const sheets = new THREE.InstancedMesh(foldedPaper(), new THREE.MeshStandardMaterial({ roughness: 0.9, side: THREE.DoubleSide }), room_);
  sheets.castShadow = sheets.receiveShadow = true;
  sheets.frustumCulled = false;
  box.add(sheets);
  const rests = pile(room_);
  const colour = new THREE.Color();
  for (let i = 0; i < room_; i++) sheets.setColorAt(i, colour.setHex(PAPER[i % papers % PAPER.length]));
  const matrix = new THREE.Matrix4(), one = new THREE.Vector3(1, 1, 1);
  const place = (i, position, turn) => sheets.setMatrixAt(i, matrix.compose(position, turn, one));
  rests.forEach((rest, i) => place(i, rest.position, rest.turn));
  sheets.count = Math.min(room_, votes * papers);

  box.rotation.y = -0.34;
  let lean = 0, leanTo = 0, frame = 0;
  const falling = [];
  let spot = { x: 0, y: 0, w: 300, h: 380, W: 300, H: 380 };

  function draw(time) {
    frame = 0;
    lean += (leanTo - lean) * 0.08;
    box.rotation.y = -0.34 + lean;
    for (const paper of [...falling]) {
      const t = Math.min(1, (time - paper.start) / paper.time);
      if (t <= 0) continue;
      fall(paper, t);
      if (t === 1) {
        falling.splice(falling.indexOf(paper), 1);
        paper.done();
      }
    }
    if (falling.length) sheets.instanceMatrix.needsUpdate = true;
    renderer.render(scene, camera);
    if (falling.length || Math.abs(leanTo - lean) > 0.0008) ask();
  }
  const ask = () => { frame ||= requestAnimationFrame(draw); };

  // Down through the slot on its edge, then flat onto the pile
  const upright = new THREE.Quaternion().setFromEuler(new THREE.Euler(Math.PI / 2, 0, 0));
  const spin = new THREE.Quaternion(), where = new THREE.Vector3();
  function fall(paper, t) {
    const { rest, i } = paper;
    const slotY = SIZE.h + 0.12;
    if (t < 0.45) {
      const k = t / 0.45;
      where.set(0, THREE.MathUtils.lerp(slotY + 0.62, slotY - 0.3, k * k), 0);
      place(i, where, upright);
    } else {
      const k = (t - 0.45) / 0.55;
      const down = k * k;
      where.set(rest.position.x * k, THREE.MathUtils.lerp(slotY - 0.3, rest.position.y, down), rest.position.z * k);
      spin.copy(upright).slerp(rest.turn, Math.min(1, k * 1.25));
      place(i, where, spin);
    }
  }

  // Puts the box over an element of the page, so the layout stays in CSS.
  // "line" is where the green paint begins, in pixels from the top of the room.
  function fit(element, line) {
    const stage = canvas.parentElement.getBoundingClientRect();
    const box_ = element.getBoundingClientRect();
    spot = { x: box_.left - stage.left, y: box_.top - stage.top, w: box_.width, h: box_.height, W: stage.width, H: stage.height };
    renderer.setPixelRatio(Math.min(devicePixelRatio, 2));
    renderer.setSize(spot.W, spot.H, false);
    const tan = Math.tan(THREE.MathUtils.degToRad(camera.fov / 2));
    const wide = SIZE.w * 1.32;
    const scale = Math.min(spot.h / (TALL + 0.24), spot.w / wide); // pixels for one unit
    const distance = spot.H / (2 * tan * scale);
    camera.aspect = spot.W / spot.H;
    camera.position.set(0, TALL / 2 + distance * 0.25, distance * 0.97);
    camera.lookAt(0, TALL / 2 - 0.02, 0);
    camera.setViewOffset(spot.W, spot.H, spot.W / 2 - (spot.x + spot.w / 2), spot.H / 2 - (spot.y + spot.h / 2), spot.W, spot.H);
    camera.updateProjectionMatrix();
    camera.updateMatrixWorld();
    if (line !== undefined) {
      const ray = new THREE.Vector3(0, 1 - 2 * line / spot.H, 0.5).unproject(camera).sub(camera.position);
      const y = camera.position.y + ray.y * ((wall.position.z - camera.position.z) / ray.z);
      wall.position.y = y + 12;
      paint.position.y = y - 6;
      stripe.position.y = y;
    }
    ask();
  }

  return {
    fit,
    // Where the slot is on the page, for papers on their way there
    slot() {
      const p = new THREE.Vector3(0, SIZE.h + 0.1, 0).applyAxisAngle(new THREE.Vector3(0, 1, 0), box.rotation.y).project(camera);
      return { x: (p.x + 1) / 2 * spot.W, y: (1 - p.y) / 2 * spot.H };
    },
    set(votes_) {
      sheets.count = Math.min(room_, votes_ * papers);
      ask();
    },
    drop(how = papers) {
      if (still) {
        sheets.count = Math.min(room_, sheets.count + how);
        ask();
        return Promise.resolve();
      }
      const first = sheets.count;
      sheets.count = Math.min(room_, first + how);
      const start = performance.now();
      return Promise.all(Array.from({ length: sheets.count - first }, (_, n) => new Promise((done) => {
        const paper = { i: first + n, rest: rests[first + n], start: start + n * 260, time: 1150, done };
        fall(paper, 0);
        falling.push(paper);
      }))).then(() => {}, ask(sheets.instanceMatrix.needsUpdate = true));
    },
    look(x) {
      if (still) return;
      leanTo = x * 0.16;
      ask();
    },
    relabel(text) {
      sticker.material.map.dispose();
      sticker.material.map = label(text);
      ask();
    },
    dispose() {
      cancelAnimationFrame(frame);
      renderer.dispose();
    },
  };
}
