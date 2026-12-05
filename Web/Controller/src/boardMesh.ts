import {
  AmbientLight, DirectionalLight, Group, Mesh, MeshStandardMaterial, OrthographicCamera,
  Scene, SRGBColorSpace, WebGLRenderer, type Material, type Texture,
} from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { boardLayout } from "./boardGeometry";

export async function drawBoardMesh(canvas: HTMLCanvasElement, seats: number, localSeat: number,
  zoom: number, signal: AbortSignal, ready: (visible: boolean) => void) {
  const renderer = new WebGLRenderer({ canvas, alpha: true, antialias: true });
  renderer.outputColorSpace = SRGBColorSpace;
  const scene = new Scene();
  const layout = boardLayout(seats, localSeat);
  const camera = new OrthographicCamera(-1, 1, 1, -1, 0.1, 10);
  camera.position.z = 4;
  scene.add(new AmbientLight(0xffeed8, 1.75));
  const light = new DirectionalLight(0xfff5e0, 2.1);
  light.position.set(-1, 2, 3);
  scene.add(light);

  const darkWell = new MeshStandardMaterial({ color: "#3b2417", roughness: 0.8 });
  const materials = new Set<Material>([darkWell]);
  const geometries = new Set<Mesh["geometry"]>();
  const textures = new Set<Texture>();
  const dispose = () => {
    renderer.dispose();
    for (const material of materials) material.dispose();
    for (const geometry of geometries) geometry.dispose();
    for (const texture of textures) texture.dispose();
  };
  signal.addEventListener("abort", dispose, { once: true });
  canvas.addEventListener("webglcontextlost", () => ready(false), { once: true, signal });

  try {
    const asset = await new GLTFLoader().loadAsync(new URL("../assets/master-piece.glb", import.meta.url).href);
    asset.scene.traverse(child => {
      if (!(child instanceof Mesh)) return;
      geometries.add(child.geometry);
      const material = child.material;
      if (!(material instanceof MeshStandardMaterial)) return;
      materials.add(material);
      if (material.map) textures.add(material.map);
      if (child.name !== "maple_body" && child.name !== "maple body") child.material = darkWell;
    });
    if (signal.aborted) { dispose(); return; }

    for (let seat = 0; seat < seats; seat++) {
      const piece = asset.scene.clone();
      piece.position.x = (634 - layout.centerX) / 1000;
      piece.position.y = (layout.centerY - 176) / 1000;
      const pivot = new Group();
      pivot.rotation.z = -layout.angle(seat);
      pivot.add(piece);
      scene.add(pivot);
    }
    // Project the static mesh into the same canonical view box as the SVG.
    // CSS fits both into the viewport. Opening/closing a move panel can resize
    // that viewport without redrawing the GLB while marbles are moving.
    const halfWidth = layout.halfWidth * zoom / 1000;
    const halfHeight = layout.halfHeight * zoom / 1000;
    camera.left = -halfWidth;
    camera.right = halfWidth;
    camera.top = halfHeight;
    camera.bottom = -halfHeight;
    camera.updateProjectionMatrix();
    const width = 1536;
    renderer.setSize(width, Math.round(width * halfHeight / halfWidth), false);
    renderer.render(scene, camera);
    ready(true);
  } catch {
    dispose();
    if (!signal.aborted) ready(false);
  }
}
