// The app windows are part of the reading order, with original screenshots for code and notes.
import Image from "next/image";
import { ScenePlayback } from "./scene-playback";
import type { DemoPhrase } from "./demo-phrases";
import type { ReactNode } from "react";

type SceneProps = {
  name: DemoPhrase;
  app: string;
  title: string;
  menu: string;
  handsFree?: boolean;
  copy: string;
  children: ReactNode;
  controls?: ReactNode;
};

const phases = [
  { state: "listening", glyph: "recording" },
  { state: "processing", pill: "processing", glyph: "processing", width: 75, height: 44 },
  { state: "inserted", pill: "inserted", glyph: "idle", width: 40, height: 37 },
] as const;

function NativeStatus({ menuBar, handsFree }: { menuBar?: boolean; handsFree: boolean }) {
  return (
    <span className={menuBar ? "menu-glyph" : "native-pill"} aria-hidden="true">
      {phases.map(phase => {
        const { state, glyph } = phase;
        const locked = state === "listening" && handsFree;
        return menuBar ? (
          <Image key={state} className={state} src={`/interface/menu-${locked ? "locked" : glyph}.png`}
            width={22} height={22} alt="" />
        ) : state === "listening" ? (
          <span key={state} className="listening pill-face">
            {locked && <><span className="pill-cancel">×</span><span className="pill-lock" /></>}
            <span className="pill-bars"><i /><i /><i /><i /><i /><i /><i /><i /><i /></span>
            {locked && <span className="pill-stop" />}
          </span>
        ) : (
          <Image key={state} className={state} src={`/interface/${phase.pill}.webp`}
            width={phase.width} height={phase.height} alt="" />
        );
      })}
    </span>
  );
}

function Scene({ name, app, menu, title, copy, children, controls, handsFree = false }: SceneProps) {
  return (
    <section className={`app-scene app-${name}`} aria-labelledby={`title-${name}`}>
      <div className="scene-copy">
        <p className="app-name">{app}</p>
        <h2 id={`title-${name}`}>{title}</h2>
        <p>{copy}</p>
        {controls}
      </div>
      <ScenePlayback name={menu} phrase={name}>
        <div className="desktop">
          <div className="desktop-menu" aria-hidden="true">
            <strong>{menu}</strong><span>File</span><span>Edit</span><span>View</span>
            <NativeStatus menuBar handsFree={handsFree} />
          </div>
          <div className="app-window">{children}</div>
          <NativeStatus handsFree={handsFree} />
        </div>
      </ScenePlayback>
    </section>
  );
}

function Screenshot({ file, alt }: { file: string; alt: string }) {
  return (
    <a className="screen-capture" href={`/examples/${file}.webp`} aria-label={`Open full-size screenshot. ${alt}`}>
      <Image src={`/examples/${file}.webp`} alt={alt} width={file === "swift-comment" ? 1280 : 1254} height={file === "swift-comment" ? 719 : 700} />
    </a>
  );
}

function Shortcuts() {
  return (
    <details className="shortcut-guide">
      <summary>Shortcuts and custom words</summary>
      <dl className="keys-preview">
        <div><dt>Dictate</dt><dd><kbd>fn</kbd> or <kbd>⌃</kbd><kbd>⌥</kbd></dd></div>
        <div><dt>Paste last transcript</dt><dd><kbd>⌃</kbd><kbd>⌘</kbd><kbd>V</kbd></dd></div>
        <div><dt>Cancel recording</dt><dd><kbd>esc</kbd></dd></div>
      </dl>
      <p>For an identifier like <code>ReechoCore</code>, add the spelling in Dictionary. Use Sounds Like for the way you say it.</p>
    </details>
  );
}

export function CodeScene() {
  return (
    <Scene name="code" menu="Code" app="Visual Studio Code" title="Leave a note in the code."
      copy="Put the cursor after the slashes and hold fn. The pill follows your voice. Release to drop the comment into the editor."
      controls={<Shortcuts />}>
      <div className="file-tab">Gesture.swift</div>
      <Screenshot file="swift-comment" alt="Swift source with the dictated comment on lines five and six." />
    </Scene>
  );
}

export function ReviewScene() {
  return (
    <Scene name="review" menu="Safari" app="GitHub · mockup" title="Tell the next reviewer what changed."
      copy="Dictate the change for your reviewer. Need the same text in an issue? Control–Command–V pastes your last transcript.">
      <div className="review-window">
        <div className="review-path">Pull requests <span>/</span> New pull request</div>
        <h3>Restore focus after closing settings</h3>
        <div className="review-tabs"><strong>Write</strong><span>Preview</span></div>
        <p className="drafted">Pressing Escape now puts the cursor back in the editor. You can keep typing without reaching for the mouse.</p>
        <div className="check-line">☑ &nbsp; Tested with the keyboard</div>
      </div>
    </Scene>
  );
}

export function PromptScene() {
  return (
    <Scene name="prompt" menu="Chat" handsFree app="AI chat · mockup" title="Talk through the prompt."
      copy="In Claude or ChatGPT, double-press fn to keep talking hands-free. The lock appears in the pill and menu bar. Press fn again to finish.">
      <div className="prompt-window">
        <div className="chat-thread">Meeting notes</div>
        <p className="chat-message">I’ve attached the notes from Tuesday.</p>
        <div className="prompt-draft">
          <p className="drafted">Pull the decisions out of this thread and put them in a checklist. Keep the open questions at the end.</p>
          <span aria-hidden="true">↑</span>
        </div>
      </div>
    </Scene>
  );
}

export function DocumentScene() {
  return (
    <Scene name="document" menu="TextEdit" app="TextEdit" title="Finish the thought offline."
      copy="Dictate a paragraph with Wi-Fi off. Reecho discards dictation audio after transcription. If History is on, you can find the text there later. Turn on Stream dictation text in General to see eligible dictation appear in short bursts in supported TextEdit documents and Stickies notes."
      controls={<a className="privacy-link" href="/privacy/">How Reecho handles your text ↗</a>}>
      <Screenshot file="listening-notes" alt="Listening notes in TextEdit. The final line reads: Keep the pause at the beginning. It makes the whole take work." />
    </Scene>
  );
}
