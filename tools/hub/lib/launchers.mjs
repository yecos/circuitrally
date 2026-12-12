// Terminal, Claude Code y Codex abiertos en la carpeta del proyecto.
// El Hub no guarda claves: cada herramienta usa su propia sesión ya iniciada en el equipo.
import { which, launchDetached, isWindows } from "./proc.mjs";

export function aiTools() {
  return { claude: which("claude"), codex: which("codex"), gh: which("gh"), git: which("git") };
}

// Terminales conocidas en Linux, por orden de preferencia (Omarchy usa Alacritty o Ghostty).
const LINUX_TERMINALS = [
  ["ghostty", (cmd) => cmd ? ["-e", ...cmd] : []],
  ["alacritty", (cmd) => cmd ? ["-e", ...cmd] : []],
  ["kitty", (cmd) => cmd || []],
  ["foot", (cmd) => cmd || []],
  ["wezterm", (cmd) => cmd ? ["start", "--", ...cmd] : ["start"]],
  ["gnome-terminal", (cmd) => cmd ? ["--", ...cmd] : []],
  ["konsole", (cmd) => cmd ? ["-e", ...cmd] : []],
  ["xterm", (cmd) => cmd ? ["-e", ...cmd] : []],
];

// Abre una terminal en root; si cmd se indica, lo ejecuta dentro (p. ej. ["claude", "INICIAR"]).
export function openTerminal(root, cmd = null, preferred = "") {
  if (isWindows) {
    const wt = which("wt");
    if (wt) {
      launchDetached(wt, ["-d", root, ...(cmd ? ["cmd", "/k", ...cmd] : [])], { cwd: root });
      return "Windows Terminal";
    }
    launchDetached("cmd.exe", ["/c", "start", "", "cmd", "/k", ...(cmd || [])], { cwd: root });
    return "cmd";
  }
  const list = preferred ? [[preferred, (c) => (c ? ["-e", ...c] : [])], ...LINUX_TERMINALS] : LINUX_TERMINALS;
  for (const [name, argsFor] of list) {
    const bin = which(name);
    if (!bin) continue;
    const dirFlag = { ghostty: "--working-directory=", alacritty: "--working-directory=", foot: "--working-directory=", kitty: "--directory=" }[name];
    const args = dirFlag ? [dirFlag + root, ...argsFor(cmd)] : argsFor(cmd); // el resto hereda la carpeta actual
    launchDetached(bin, args, { cwd: root });
    return name;
  }
  throw new Error("No se encontró ninguna terminal. Indica una en Configuración.");
}

export function startAssistant(root, which_, prompt, preferredTerminal) {
  const tools = aiTools();
  const bin = tools[which_];
  if (!bin) throw new Error(`${which_ === "claude" ? "Claude Code" : "Codex"} no está instalado en este equipo.`);
  const name = which_ === "claude" ? "claude" : "codex";
  return openTerminal(root, prompt ? [name, prompt] : [name], preferredTerminal);
}

export const START_PROMPT = "INICIAR";
export const START_INSTRUCTIONS = `INICIAR

Trabajas en Circuit Rally. Lee AGENTS.md y ejecuta INICIAR (node tools/hub/rally.mjs iniciar).
Resume el estado, los avances recientes del otro desarrollador y mis tareas, y espera mis instrucciones.
Al terminar la sesión, ejecuta FINALIZAR con un resumen breve.`;
