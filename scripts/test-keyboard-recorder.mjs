// Run with node --test scripts/test-keyboard-recorder.mjs. No audio devices.
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import { test } from 'node:test'
import assert from 'node:assert/strict'

const page = readFileSync(new URL('../FoiliOS/FoilKeyboard/Record.html', import.meta.url), 'utf8')
const script = recorderScript(page)

function recorderScript(html) {
  const scripts = [...html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script\b([^>]*)>/gi)]
  assert.equal(scripts.length, 1, 'Record.html must contain exactly one inline script')
  const [, startAttributes, source, endAttributes] = scripts[0]
  assert.ok(!startAttributes.trim() && !endAttributes.trim(), 'Record.html must use a plain inline script')
  assert.ok(source.trim(), 'Record.html recorder script must not be empty')
  return source
}

test('recorder tags are case-insensitive and preserve script contents', () => {
  const source = 'const tagLabel = "<script>"; startRecording()'
  assert.equal(recorderScript(`<SCRIPT>${source}</ScRiPt  >`), source)
})

test('missing, external, empty or multiple recorder scripts fail clearly', () => {
  assert.throws(() => recorderScript(''), /exactly one inline script/)
  assert.throws(() => recorderScript('<script src="other.js"></script>'), /plain inline script/)
  assert.throws(() => recorderScript('<script>record()</script\t\n extra>'), /plain inline script/)
  assert.throws(() => recorderScript('<script> </script>'), /must not be empty/)
  assert.throws(() => recorderScript(page + '<SCRIPT>other()</SCRIPT>'), /exactly one inline script/)
})

function keyboard({ denied = false, pause, bytes = 7 } = {}) {
  const events = [], meter = []
  const button = { setAttribute() {} }
  const listeners = {}
  const addEventListener = (name, fn) => { listeners[name] = fn }
  const state = { events, meter, button, listeners, volume: 0, stopped: false, requests: 0 }
  const track = { stop() { state.stopped = true } }
  const stream = { getAudioTracks: () => [track], getTracks: () => [track] }
  class MediaRecorder {
    static isTypeSupported(type) { return type === 'audio/mp4' }
    constructor(stream, options) { state.bitRate = options.audioBitsPerSecond }
    start() { this.state = 'recording' }
    stop() {
      this.state = 'inactive'
      queueMicrotask(() => {
        this.ondataavailable({ data: new Blob([new Uint8Array(bytes)]) })
        this.onstop()
      })
    }
  }
  const context = {
    document: { querySelector: () => button, addEventListener },
    window: { foilClipMilliseconds: 600000, foilAudioBitRate: 40000, foilPauseSeconds: pause, MediaRecorder, addEventListener, webkit: { messageHandlers: {
      recorder: { postMessage: ({ event, data }) => event === "level" ? meter.push(Number(data)) : events.push(event) }
    } } },
    navigator: { mediaDevices: { async getUserMedia(options) {
      state.requests++
      assert.equal(options.video, false)
      if (denied) throw { name: 'NotAllowedError' }
      return stream
    } } },
    MediaRecorder, Float32Array, Blob,
    AudioContext: class {
      async resume() {}
      async close() {}
      createAnalyser() { return { getFloatTimeDomainData: a => a.fill(state.volume) } }
      createMediaStreamSource() { return { connect() {} } }
    },
    FileReader: class {
      readAsDataURL() { this.result = 'data:audio/mp4;base64,ZmFrZQ=='; this.onload() }
    },
    setInterval(fn) { state.tick = fn }, setTimeout(fn, ms) { state.limit = fn; state.limitMs = ms },
    clearInterval() { state.tick = () => {} }, clearTimeout() {}
  }
  runInNewContext(script, context)
  state.sample = (level, n) => { state.volume = level; for (let i=0; i<n; i++) state.tick() }
  return state
}

test('a tap, speech, then a pause stops capture and returns exactly one clip', async () => {
  const k = keyboard({pause: 5})
  assert.equal(k.requests, 0)
  await k.button.onclick()
  k.sample(0, 45)
  k.sample(0.04, 8)
  k.sample(0, 99)
  assert.equal(k.stopped, false)
  k.sample(0, 2)
  await Promise.resolve()
  assert.equal(k.stopped, true)
  assert.deepEqual(k.events, ['ready', 'starting', 'listening', 'stopped', 'audio'])
})
test('denial never starts recording', async () => {
  const k = keyboard({ denied: true })
  await k.button.onclick()
  assert.deepEqual(k.events, ['ready','starting','denied'])
})
test('closing the keyboard before or during capture drops the clip', async () => {
  for (const early of [true, false]) {
    const k = keyboard()
    const start = k.button.onclick()
    if (!early) { await start; k.sample(0.04, 8) }
    k.listeners.pagehide()
    await start
    assert.equal(k.stopped, true)
    assert.equal(k.events.includes('audio'), false)
  }
})
test('silence at the time limit releases the mic without sending audio', async () => {
  const k = keyboard()
  await k.button.onclick()
  k.limit()
  await Promise.resolve()
  assert.equal(k.stopped, true)
  assert.equal(k.events.at(-1), 'silent')
  assert.equal(k.events.includes('audio'), false)
})
test('speech followed by steady fan noise finishes before the recording limit', async () => {
  const k = keyboard({pause: 5})
  await k.button.onclick()
  k.sample(0, 20)
  for (let i=0; i<10; i++) { k.sample(0.045, 2); k.sample(0.012, 2) }
  for (let i=0; i<52; i++) { k.sample(0.009, 1); k.sample(0.007, 1) }
  await Promise.resolve()
  assert.equal(k.stopped, true)
  assert.equal(k.events.filter(event => event === 'audio').length, 1)
})
test('a quiet second clause after loud speech is not mistaken for a pause', async () => {
  const k = keyboard({pause: 5})
  await k.button.onclick()
  k.sample(0.06, 16)
  for (let i=0; i<60; i++) { k.sample(0.014, 2); k.sample(0.005, 2) }
  assert.equal(k.stopped, false)
  k.sample(0, 102)
  await Promise.resolve()
  assert.equal(k.events.at(-1), 'audio')
})
test('steady input alone does not trigger the new pause detector', async () => {
  const k = keyboard({pause: 5})
  await k.button.onclick()
  k.sample(0.008, 250)
  assert.equal(k.stopped, false)
  k.listeners.pagehide()
  assert.equal(k.stopped, true)
  assert.equal(k.events.includes('audio'), false)
})
test('discard during a noisy pause releases capture without a delayed result', async () => {
  const k = keyboard({pause: 5})
  await k.button.onclick()
  k.sample(0.04, 20)
  k.sample(0.008, 27)
  k.listeners.pagehide()
  k.sample(0.008, 50)
  k.limit()
  await Promise.resolve()
  assert.equal(k.stopped, true)
  assert.equal(k.events.includes('audio'), false)
})

test('meter follows the actual signal and stops when the mic is released', async () => {
  const k = keyboard()
  await k.button.onclick()
  k.sample(0, 4)
  k.sample(.004, 4)
  k.sample(.04, 4)
  k.sample(.9, 4)
  k.sample(0, 2)
  assert.deepEqual(k.meter, [0, 0, 3, 3, 8, 8, 12, 12, 0])
  k.listeners.pagehide()
  k.sample(.4, 6)
  assert.equal(k.meter.length, 9)
})

for (const pause of [2, 5, 10]) {
  test('resuming speech resets the whole delay for ' + pause, async () => {
    const seconds = pause
    for (const background of [0, .008]) {
      const k = keyboard({pause})
      await k.button.onclick()
      for (let i=0; i<2; i++) {
        k.sample(.04, 12)
        k.sample(background, seconds*20 - 1)
        assert.equal(k.stopped, false)
      }
      k.sample(background, 1)
      await Promise.resolve()
      assert.equal(k.stopped, true)
      assert.equal(k.events.filter(x => x === 'audio').length, 1)
    }
  })
}
test('Manual ignores silence and steady background, then finishes on tap', async () => {
  const k = keyboard({pause: 0})
  await k.button.onclick()
  k.sample(.05, 20)
  k.sample(.008, 280)
  k.sample(0, 310)
  assert.equal(k.stopped, false)
  await k.button.onclick()
  assert.equal(k.events.filter(x => x === 'audio').length, 1)
})

test('second tap finishes immediately without waiting out the selected delay', async () => {
  for (const pause of [2, 5, 10]) {
    const k = keyboard({pause})
    await k.button.onclick()
    k.sample(.05, 16)
    k.sample(0, 10)
    assert.equal(k.stopped, false)
    await k.button.onclick()
    k.sample(0, 210)
    assert.equal(k.stopped, true)
    assert.equal(k.events.filter(x => x === 'audio').length, 1)
  }
})

test('manual mode keeps the direct recording time limit', async () => {
  const k = keyboard({pause: 0})
  await k.button.onclick()
  assert.equal(k.limitMs, 600000)
  assert.equal(k.bitRate, 40000)
  k.sample(.05, 20)
  k.limit()
  await Promise.resolve()
  assert.equal(k.stopped, true)
  assert.equal(k.events.filter(x => x === 'audio').length, 1)
})

test('isolated spikes during a pause do not restart the keyboard timer', async () => {
  for (const pause of [2, 5, 10]) {
    const k = keyboard({pause})
    await k.button.onclick()
    k.sample(.04, 12)
    for (let i=0; i<pause; i++) {
      k.sample(.001, 10)
      k.sample(.018, 1)
      k.sample(.001, 9)
    }
    await Promise.resolve()
    assert.equal(k.stopped, true)
    assert.equal(k.events.filter(x => x === 'audio').length, 1)
  }
})

test('speech across the deadline blocks stopping and gets a fresh pause', async () => {
  const k = keyboard({pause: 5})
  await k.button.onclick()
  k.sample(.04, 12)
  k.sample(.001, 99)
  k.sample(.02, 1)
  k.sample(.001, 2)
  assert.equal(k.stopped, false)
  k.sample(.02, 1)
  k.sample(.001, 99)
  assert.equal(k.stopped, false)
  k.sample(.001, 1)
  assert.equal(k.stopped, true)
})

test('isolated spikes alone never qualify as a phrase', async () => {
  const k = keyboard({pause: 5})
  await k.button.onclick()
  for (let i=0; i<12; i++) {
    k.sample(.02, 1)
    k.sample(0, 4)
  }
  k.sample(0, 110)
  assert.equal(k.stopped, false)
  k.listeners.pagehide()
})

for (const pause of [undefined, 99, null]) {
  test('missing or invalid pause setting waits for a second tap: ' + pause, async () => {
    const k = keyboard({pause})
    await k.button.onclick()
    k.sample(.04, 15)
    k.sample(0, 320)
    assert.equal(k.stopped, false)
    await k.button.onclick()
    assert.equal(k.events.filter(event => event === 'audio').length, 1)
  })
}

test('a long clip crosses the bridge in bounded pieces with one final audio event', async () => {
  const k = keyboard({pause: 0, bytes: 4 * 1024 * 1024})
  await k.button.onclick()
  k.sample(.05, 20)
  k.limit()
  k.limit()
  await Promise.resolve()
  assert.equal(k.events.filter(x => x === 'chunk').length, 21)
  assert.equal(k.events.filter(x => x === 'audio').length, 1)
  assert.equal(k.events.at(-1), 'audio')
})
