// Models the spoken phrase as a continuous, rounded oscilloscope trace.
import * as THREE from "three";
import { mergeGeometries } from "three/addons/utils/BufferGeometryUtils.js";
import envelope from "./voice-envelope.json";

// Longitudinal contours share one envelope. Their timing separates at loud syllables.
function voiceTrace() {
  const strands = [-2, -1, 0, 1, 2].map((lane) => {
    const points: THREE.Vector3[] = [];
    for (let i = 0; i <= 240; i++) {
      const t = i / 240;
      let energy = 0,
        weights = 0;
      for (let j = 0; j < envelope.length; j++) {
        const distance = (j / (envelope.length - 1) - t) * 30;
        const weight = Math.exp(-distance * distance);
        energy += (envelope[j] * weight) / 100;
        weights += weight;
      }
      const level = energy / weights;
      const phase =
        2 * Math.PI * (3.75 * t + 0.075 * Math.sin(2 * Math.PI * t));
      const lag = lane * (0.08 + 0.42 * level);
      points.push(
        new THREE.Vector3(
          10 * (t - 0.5),
          (0.27 + 1.8 * level) * Math.sin(phase + lag) +
            0.2 * Math.sin(2 * Math.PI * t) +
            lane * 0.065,
          0.42 * Math.cos(phase + lag) + lane * 0.105,
        ),
      );
    }
    const radius = 0.104 - Math.abs(lane) * 0.019;
    const tube = new THREE.TubeGeometry(
      new THREE.CatmullRomCurve3(points),
      360,
      radius,
      20,
      false,
    );
    const colors = new Float32Array(tube.getAttribute("position").count).fill(
      lane,
    );
    tube.setAttribute("lane", new THREE.BufferAttribute(colors, 1));
    return tube;
  });
  const geometry = mergeGeometries(strands);
  strands.forEach((strand) => strand.dispose());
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
  const geometry = voiceTrace();
  const material = new THREE.ShaderMaterial({
    uniforms: { travel: { value: 0 } },
    vertexShader: `
      attribute float lane; varying float band; uniform float travel; varying vec3 n; varying vec2 coord; varying vec3 eye;
      void main() {
        band = lane; vec3 point = position;
        point.y += .24 * sin(10. * uv.x + travel) + .1 * cos(19. * uv.x - travel);
        vec4 p = modelViewMatrix * vec4(point, 1.);
        n = normalMatrix * normal; coord = uv; eye = -p.xyz;
        gl_Position = projectionMatrix * p;
      }`,
    fragmentShader: `
      varying float band; varying vec3 n; varying vec2 coord; varying vec3 eye;
      void main() {
        vec3 normal = normalize(n) * (gl_FrontFacing ? 1. : -1.);
        vec3 reflection = reflect(-normalize(eye), normal);
        float light = .53 + .47 * dot(normal, normalize(vec3(-.35,.80,1.)));
        float stripe = .5 + .5 * sin(1.3 * band + 4. * coord.x);
        vec3 enamel = mix(vec3(.58,.07,.36),vec3(1.,.41,.57),stripe);
        enamel = mix(enamel,vec3(1.,.69,.41),smoothstep(.78,.99,stripe)*.91);
        vec3 ink = enamel * (.54 + .47 * light);
        ink += vec3(.53,.42,.46) * smoothstep(.62,.93,reflection.y);
        ink += vec3(.22,.13,.23) * pow(1. - abs(dot(normal,normalize(eye))), 2.);
        gl_FragColor = vec4(ink,1.);
      }`,
  });
  const wave = new THREE.Mesh(geometry, material);
  scene.add(wave);
  const slots = Array.from(
    document.querySelectorAll<HTMLElement>(".wave-seat"),
  );
  const poses = [
    [0.08, -0.12, 0.12],
    [0.48, 0.54, -0.32],
    [-0.2, -0.65, 0.42],
    [0.45, 0.35, -0.42],
    [-0.18, -0.18, 0.1],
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
    // A view offset composes the object without distorting the shape of the projected wave.
    camera.setViewOffset(
      width,
      height,
      width / 2 - x,
      height / 2 - y,
      width,
      height,
    );
    const span = mix(a.width, b.width);
    wave.scale.setScalar((span * units) / 10);
    if (i === 0) wave.scale.y *= mix(0.68, 1);
    material.uniforms.travel.value = (i + t) * 2.2;
    wave.rotation.set(
      mix(poses[i][0], poses[i + 1][0]),
      mix(poses[i][1], poses[i + 1][1]),
      mix(poses[i][2], poses[i + 1][2]),
    );
    if (shortcut?.getAttribute("data-listening") === "true") {
      const beat = performance.now() / 300;
      material.uniforms.travel.value += beat;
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
