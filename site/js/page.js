import { Extrusion } from "./extrude.js";

const REPO = "designbyproxy/CompyCoach";
const BREAK_SECONDS = 180; // the page's own break interval
const IDLE_LIMIT = 120_000; // like the app: a break that comes due while you're idle waits for you
const GRACE_SECONDS = 120; // and you get two minutes after coming back
const WORDS = ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve"];

// The sample breaks rotate through the rep exercises at their starting targets.
const SAMPLES = [
  { name: "Squats", target: 10, noun: "squats" },
  { name: "Push-ups", target: 8, noun: "push-ups" },
  { name: "Sit-ups", target: 12, noun: "sit-ups" },
];

const store = {
  get(key) { try { return JSON.parse(sessionStorage.getItem(key)); } catch { return null; } },
  set(key, value) { try { sessionStorage.setItem(key, JSON.stringify(value)); } catch {} },
};

// ---------- Exercise count: one [data-exercise] row per exercise ----------

const count = document.querySelectorAll("[data-exercise]").length;
document.querySelectorAll("[data-count]").forEach((el) => { el.dataset.text = String(count); el.textContent = String(count); });
document.querySelectorAll("[data-count-word]").forEach((el) => { el.textContent = WORDS[count] ?? String(count); });

// ---------- Hero numeral ----------

const fontsReady = document.fonts
  ? Promise.race([
      document.fonts.load('900 100px "Big Shoulders"'),
      new Promise((resolve) => setTimeout(resolve, 2500)),
    ]).catch(() => {})
  : Promise.resolve();

fontsReady.then(() => {
  const numeral = document.querySelector(".numeral");
  if (numeral) new Extrusion(numeral).play(0.3);
});

// ---------- Reveal on scroll ----------

const revealer = new IntersectionObserver((entries) => {
  for (const entry of entries) {
    if (!entry.isIntersecting) continue;
    entry.target.classList.add("visible");
    revealer.unobserve(entry.target);
  }
}, { rootMargin: "0px 0px -8% 0px", threshold: 0.1 });
document.querySelectorAll(".reveal").forEach((el) => revealer.observe(el));

// ---------- Latest version from GitHub ----------

(async () => {
  let version = store.get("cc-version");
  if (!version) {
    try {
      const response = await fetch(`https://api.github.com/repos/${REPO}/releases/latest`, {
        headers: { Accept: "application/vnd.github+json" },
      });
      if (response.ok) version = (await response.json()).tag_name?.replace(/^v/, "");
      if (version) store.set("cc-version", version);
    } catch {}
  }
  if (version && /^\d+(\.\d+)*$/.test(version)) {
    document.querySelectorAll("[data-version]").forEach((el) => { el.textContent = version; });
  }
})();

// ---------- Links that open an FAQ answer ----------

document.querySelectorAll("[data-open-details]").forEach((link) => {
  link.addEventListener("click", () => {
    const target = document.querySelector(link.getAttribute("href"));
    if (target instanceof HTMLDetailsElement) target.open = true;
  });
});

// ---------- The page's own break ----------

const countdown = document.querySelector("[data-countdown]");
const countdownLabel = document.querySelector("[data-countdown-label]");
const countdownValue = document.querySelector("[data-countdown-value]");
const dialog = document.querySelector("#break");
const form = dialog.querySelector("[data-break-form]");
const input = dialog.querySelector("#reps");
const confirmButton = dialog.querySelector("[data-break-confirm]");
const result = dialog.querySelector("[data-break-result]");
const resultTitle = dialog.querySelector("[data-result-title]");
const resultBody = dialog.querySelector("[data-result-body]");
const nameEl = dialog.querySelector("[data-break-name]");
const targetEl = dialog.querySelector("[data-break-target]");

let remaining = BREAK_SECONDS;
let lastActive = Date.now();
let state = store.get("cc-break-done") ? "done" : "counting"; // counting | waiting | open | done
let sample = SAMPLES[0];
let extrusion = null;

const format = (s) => `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;

function render() {
  countdown.classList.toggle("is-soon", state === "counting" && remaining <= 10);
  if (state === "counting") {
    countdownLabel.innerHTML = '<span class="wide-only">Next </span>break';
    countdownValue.textContent = format(remaining);
  } else if (state === "waiting") {
    countdownLabel.innerHTML = '<span class="wide-only">Next </span>break';
    countdownValue.textContent = "Waiting for you";
  } else if (state === "done") {
    const tally = store.get("cc-tally");
    countdownLabel.textContent = "Today";
    countdownValue.textContent = !tally ? "No breaks yet"
      : tally.breaks === 1 ? `${tally.last}` : `${tally.breaks} breaks`;
  }
}

function tick() {
  if (document.hidden || (state !== "counting" && state !== "waiting")) return;
  if (state === "counting" && remaining > 0) remaining -= 1;
  if (remaining > 0) return render();
  if (Date.now() - lastActive > IDLE_LIMIT) state = "waiting";
  else openBreak();
  render();
}

for (const type of ["pointermove", "pointerdown", "keydown", "scroll", "wheel", "touchstart"]) {
  addEventListener(type, () => {
    lastActive = Date.now();
    if (state === "waiting") {
      state = "counting";
      remaining = GRACE_SECONDS;
      render();
    }
  }, { passive: true });
}

function openBreak() {
  if (dialog.open) return;
  const index = (store.get("cc-sample") ?? 0) % SAMPLES.length;
  sample = SAMPLES[index];
  store.set("cc-sample", index + 1);
  state = "open";

  nameEl.textContent = sample.name;
  targetEl.dataset.text = String(sample.target);
  form.hidden = false;
  result.hidden = true;
  input.value = "";
  confirmButton.disabled = true;

  document.documentElement.style.overflow = "hidden";
  dialog.showModal();
  requestAnimationFrame(() => dialog.classList.add("is-open"));

  fontsReady.then(() => {
    if (!extrusion) extrusion = new Extrusion(targetEl);
    else extrusion.setText(String(sample.target));
    extrusion.reset();
    extrusion.play(0.35);
  });

  // On a phone, the keyboard would cover the ask, so wait for a tap on the field.
  if (matchMedia("(pointer: coarse)").matches) input.blur();
  else input.focus();
}

function finish(n) {
  const tally = store.get("cc-tally") ?? { breaks: 0 };
  tally.breaks += 1;
  tally.last = `${n} ${sample.noun}`;
  store.set("cc-tally", tally);

  let title, body;
  if (n === 0) {
    title = "Fair enough.";
    body = "Nobody's checking. The app runs on the honor system too, and it asks again in about an hour.";
  } else if (n > sample.target * 3) {
    title = `${n}. Sure.`;
    body = "The app would believe you too, and raise your target to match. Choose your numbers wisely.";
  } else if (n >= sample.target) {
    title = "Logged.";
    body = "Well, noted. This is a website, so it forgets the moment you close the tab. The app remembers, and once you're hitting your target most of the week, it asks for a little more.";
  } else {
    title = "Close enough.";
    body = "The app keeps track. Miss often enough and the target comes down, so the honest number is the useful one.";
  }
  resultTitle.textContent = title;
  resultBody.textContent = body;
  form.hidden = true;
  result.hidden = false;
  resultTitle.focus();
}

input.addEventListener("input", () => {
  const digits = input.value.replace(/\D/g, "").slice(0, 3);
  if (digits !== input.value) input.value = digits;
  confirmButton.disabled = digits === "";
});

form.addEventListener("submit", (event) => {
  event.preventDefault();
  if (input.value === "") return;
  finish(parseInt(input.value, 10));
});

dialog.querySelectorAll("[data-break-close]").forEach((button) => {
  button.addEventListener("click", () => dialog.close());
});

dialog.addEventListener("close", () => {
  dialog.classList.remove("is-open");
  document.documentElement.style.overflow = "";
  state = "done";
  store.set("cc-break-done", true);
  render();
  countdown.focus({ preventScroll: true });
});

countdown.addEventListener("click", openBreak);

render();
setInterval(tick, 1000);
