// Lets visitors hear DeskChips' chimes: the same files the app plays.
(function () {
  const box = document.getElementById("chimes");
  if (!box) return;
  const cache = {};
  let current = null;   // { audio, button, left }

  const audio = (name) => (cache[name] ||= new Audio(`sounds/${name}.wav`));
  const selected = () => box.querySelector("input[name=chime]:checked").value;

  function stop() {
    if (!current) return;
    current.audio.pause();
    current.audio.currentTime = 0;
    current.audio.onended = null;
    current.button.classList.remove("playing");
    if (current.button.classList.contains("play-app")) current.button.textContent = "Play it like the app does";
    current = null;
  }

  function play(name, button, times) {
    const same = current && current.button === button;
    stop();
    if (same) return;   // a second click stops it
    const a = audio(name);
    current = { audio: a, button, left: times };
    button.classList.add("playing");
    if (button.classList.contains("play-app")) button.textContent = "Stop";
    a.onended = () => {
      if (!current || current.audio !== a) return;
      current.left -= 1;
      if (current.left > 0) { a.currentTime = 0; a.play(); } else stop();
    };
    a.currentTime = 0;
    a.play().catch(stop);
  }

  box.addEventListener("click", (e) => {
    const b = e.target.closest("button");
    if (!b) return;
    if (b.classList.contains("play-app")) play(selected(), b, 3);
    else {
      box.querySelector(`#chime-${b.dataset.sound}`).checked = true;
      play(b.dataset.sound, b, 1);
    }
  });
  // Choosing a chime plays it once, like the app's menu does.
  box.addEventListener("change", (e) => {
    if (e.target.name !== "chime") return;
    play(e.target.value, box.querySelector(`.play[data-sound="${e.target.value}"]`), 1);
  });
})();
