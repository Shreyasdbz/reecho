// Folds the amplitude envelope of the demo sentence into a single strip of ribbed metal.
import * as THREE from "three";
import envelope from "./voice-envelope.json";

function tape() {
  const along = 1024,
    across = 12;
  const positions = [],
    uvs = [],
    indices = [];
  for (let i = 0; i <= along; i++) {
    const t = i / along;
    const turn = t * Math.PI * 2.35 - 1.24;
    const sample = t * (envelope.length - 1);
    const amplitude =
      THREE.MathUtils.lerp(
        envelope[Math.floor(sample)],
        envelope[Math.ceil(sample)],
        sample % 1,
      ) / 100;
    const taper = Math.pow(Math.sin(Math.PI * t), 0.55);
    const width = 0.03 + taper * (0.52 + amplitude * 0.25);
    for (let j = 0; j <= across; j++) {
      const v = (2 * j) / across - 1;
      const radius = 1 + width * v;
      const flute = 0.025 * Math.cos(t * Math.PI * 300) * taper;
      positions.push(
        (t - 0.5) * 4.15 + v * width * 0.34 + flute,
        radius * Math.sin(turn) + (t - 0.5) * 0.52,
        radius * Math.cos(turn) + 0.1 * (1 - v * v),
      );
      uvs.push(t, j / across);
      if (i < along && j < across) {
        const a = i * (across + 1) + j,
          b = a + across + 1;
        indices.push(a, b, a + 1, a + 1, b, b + 1);
      }
    }
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute(
    "position",
    new THREE.Float32BufferAttribute(positions, 3),
  );
  geometry.setAttribute("uv", new THREE.Float32BufferAttribute(uvs, 2));
  geometry.setIndex(indices);
  geometry.computeVertexNormals();
  return geometry;
}

export function mountSculpture(canvas: HTMLCanvasElement) {
  const renderer = new THREE.WebGLRenderer({
    canvas,
    alpha: true,
    antialias: true,
  });
  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(32, 1, 0.1, 80);
  camera.position.z = 10;
  const geometry = tape();
  const material = new THREE.ShaderMaterial({
    side: THREE.DoubleSide,
    vertexShader: `
      varying vec3 n; varying vec2 coord; varying vec3 eye;
      void main() {
        vec4 p = modelViewMatrix * vec4(position, 1.);
        n = normalMatrix * normal; coord = uv; eye = -p.xyz;
        gl_Position = projectionMatrix * p;
      }`,
    fragmentShader: `
      varying vec3 n; varying vec2 coord; varying vec3 eye;
      void main() {
        vec3 normal = normalize(n) * (gl_FrontFacing ? 1. : -1.);
        vec3 reflection = reflect(-normalize(eye), normal);
        float studio = smoothstep(-.8,.95,reflection.y);
        vec3 ink = mix(vec3(.16,.035,.105),vec3(.78,.34,.55),studio);
        float foil = smoothstep(.48,.76,reflection.x*.72 + reflection.y*.64);
        ink = mix(ink,vec3(.99,.85,.82),foil*.96);
        ink += vec3(.18,.14,.16) * exp(-10.*abs(reflection.x+.36));
        ink += .12 * pow(abs(coord.y*2.-1.),14.);
        gl_FragColor = vec4(ink,1.);
      }`,
  });
  const wave = new THREE.Mesh(geometry, material);
  scene.add(wave);
  const slots = Array.from(
    document.querySelectorAll<HTMLElement>(".wave-seat"),
  );
  const poses = [
    [0.28, -0.4, 0.18],
    [0.48, 0.78, -0.78],
    [0.36, 1.32, -0.2],
    [-0.55, 1.85, 0.64],
    [0.26, 2.65, -0.32],
  ];
  const shortcut = document.querySelector(".shortcut");
  const gesture = new MutationObserver(schedule);
  if (shortcut)
    gesture.observe(shortcut, {
      attributes: true,
      attributeFilter: ["data-listening"],
    });
  let frame = 0;
  function draw() {
    frame = 0;
    const width = canvas.clientWidth,
      height = canvas.clientHeight;
    if (!width || !height || slots.length !== poses.length) return;
    const ratio = Math.min(window.devicePixelRatio, 1.6);
    if (
      canvas.width !== Math.floor(width * ratio) ||
      canvas.height !== Math.floor(height * ratio)
    ) {
      renderer.setPixelRatio(ratio);
      renderer.setSize(width, height, false);
      camera.aspect = width / height;
      camera.updateProjectionMatrix();
    }
    const seats = slots.map((el) => el.getBoundingClientRect());
    const center = (r: DOMRect) => r.top + r.height / 2;
    let i = 0;
    while (i < seats.length - 2 && center(seats[i + 1]) < height / 2) i++;
    const a = seats[i],
      b = seats[i + 1];
    const t = THREE.MathUtils.smoothstep(height / 2, center(a), center(b));
    const mix = (x: number, y: number) => THREE.MathUtils.lerp(x, y, t);
    const units =
      (2 *
        camera.position.z *
        Math.tan(THREE.MathUtils.degToRad(camera.fov / 2))) /
      height;
    const x = mix(a.left + a.width / 2, b.left + b.width / 2);
    const y = mix(center(a), center(b));
    // A view offset composes the object without distorting the far side of the ribbon.
    camera.setViewOffset(
      width,
      height,
      width / 2 - x,
      height / 2 - y,
      width,
      height,
    );
    wave.scale.setScalar((mix(a.width, b.width) * units) / 4.65);
    wave.rotation.set(
      mix(poses[i][0], poses[i + 1][0]),
      mix(poses[i][1], poses[i + 1][1]),
      mix(poses[i][2], poses[i + 1][2]),
    );
    if (shortcut?.getAttribute("data-listening") === "true") {
      const beat = performance.now() / 300;
      wave.scale.y *= 1.07 + 0.045 * Math.sin(beat);
      wave.rotation.x += 0.1 * Math.sin(beat);
      schedule();
    }
    renderer.render(scene, camera);
    if (!renderer.getContext().isContextLost()) canvas.dataset.ready = "true";
  }
  function schedule() {
    if (!frame) frame = requestAnimationFrame(draw);
  }
  const observer = new ResizeObserver(schedule);
  observer.observe(document.body);
  observer.observe(canvas);
  window.addEventListener("scroll", schedule, { passive: true });
  schedule();
  return () => {
    observer.disconnect();
    gesture.disconnect();
    window.removeEventListener("scroll", schedule);
    cancelAnimationFrame(frame);
    delete canvas.dataset.ready;
    geometry.dispose();
    material.dispose();
    renderer.dispose();
  };
}
