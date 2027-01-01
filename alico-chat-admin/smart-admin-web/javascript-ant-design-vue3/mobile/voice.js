// 每对成员使用一条双向音频连接。上麦后替换音轨，避免每次切换重新协商。
export function voiceMesh(uid, send) {
  const peers = new Map();
  let local;
  function stop() {
    local?.getTracks().forEach(track => track.stop());
    local = null;
    for (const { sender } of peers.values()) sender.replaceTrack(null);
  }
  function remove(id) {
    const link = peers.get(id);
    link.pc.close();
    link.audio.srcObject = null;
    peers.delete(id);
  }
  async function signal(id, link, type) {
    const { pc } = link;
    await pc.setLocalDescription(type === 'offer' ? await pc.createOffer() : await pc.createAnswer());
    if (pc.iceGatheringState !== 'complete') {
      await new Promise(resolve => {
        const timer = setTimeout(resolve, 3500);
        pc.onicegatheringstatechange = () => {
          if (pc.iceGatheringState === 'complete') {
            clearTimeout(timer);
            resolve();
          }
        };
      });
    }
    if (peers.get(id) === link) await send(type, id, pc.localDescription.sdp);
  }
  function open(id) {
    const pc = new RTCPeerConnection();
    const audio = new Audio();
    audio.autoplay = true;
    audio.muted = true;
    const sender = pc.addTransceiver('audio', { direction: 'sendrecv' }).sender;
    pc.ontrack = e => { audio.srcObject = new MediaStream([e.track]); };
    const link = { pc, audio, sender };
    peers.set(id, link);
    return link;
  }
  return {
    async start() {
      if (!navigator.mediaDevices?.getUserMedia) throw Error('语音需要 HTTPS 或本机浏览器');
      local = await navigator.mediaDevices.getUserMedia({ audio: true });
      for (const { sender } of peers.values()) await sender.replaceTrack(local.getAudioTracks()[0]);
    },
    stop,
    async sync(room) {
      const members = room.members.filter(m => m.uid !== uid);
      for (const id of peers.keys()) if (!members.some(m => m.uid === id)) remove(id);
      if (!room.members.find(m => m.uid === uid)?.mic && local) stop();
      for (const m of members) {
        if (!peers.has(m.uid) && uid < m.uid) {
          const link = open(m.uid);
          if (local) await link.sender.replaceTrack(local.getAudioTracks()[0]);
          await signal(m.uid, link, 'offer');
        }
      }
      for (const msg of room.signals) {
        if (!members.some(m => m.uid === msg.from)) continue;
        if (msg.type === 'offer') {
          if (peers.has(msg.from)) remove(msg.from);
          const link = open(msg.from);
          await link.pc.setRemoteDescription(msg);
          if (local) await link.sender.replaceTrack(local.getAudioTracks()[0]);
          await signal(msg.from, link, 'answer');
        } else {
          const link = peers.get(msg.from);
          if (link?.pc.signalingState === 'have-local-offer') await link.pc.setRemoteDescription(msg);
        }
      }
      for (const m of members) {
        const link = peers.get(m.uid);
        if (link) link.audio.muted = m.muted || !m.mic;
      }
    },
    async listen() {
      for (const { audio } of peers.values()) if (audio.srcObject) await audio.play();
    },
    close() {
      stop();
      for (const id of peers.keys()) remove(id);
    },
  };
}
