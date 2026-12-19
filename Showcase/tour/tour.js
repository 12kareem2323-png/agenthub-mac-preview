'use strict';
const film = document.querySelector('video');
const notice = document.getElementById('notice');
const menu = document.getElementById('chapter-menu');
const chapters = Array.from(menu.querySelectorAll('button'));
const follow = document.getElementById('follow');
const line = document.getElementById('current-line');
const english = film.querySelector('track');
function followText() {
    if (line.hidden) return;
    // WebKit can rebuild the text tracks when playback starts. Hidden mode
    // keeps the cues readable without forcing an overlay on the video.
    const track = english.track;
    if (track.mode === 'disabled') track.mode = 'hidden';
    const time = film.currentTime;
    const cue = Array.from(track.cues || []).find(item=>time>=item.startTime && time<item.endTime);
    const text = cue ? cue.text.replaceAll('\n',' ') :
        film.ended ? 'End of the walkthrough.' : 'Loading captions…';
    if (line.textContent!==text) line.textContent=text;
}
function closeText() {
    line.hidden=true;
    line.textContent='';
    follow.setAttribute('aria-pressed','false');
    if (english.track?.mode==='hidden') english.track.mode='disabled';
}
const markChapter = () => {
    const current = chapters.filter(item => Number(item.dataset.start) <= film.currentTime).pop();
    for (const item of chapters) {
        if (item === current) item.setAttribute('aria-current', 'time');
        else item.removeAttribute('aria-current');
    }
};
const showError = () => {
    menu.hidden = true;
    follow.hidden = true;
    closeText();
    notice.textContent = 'Video unavailable in this browser. Try the MP4 link or read the walkthrough below.';
};
if (film.error || !film.canPlayType('video/mp4')) {
    showError();
} else {
    film.addEventListener('error', showError);
    if (english.track && film.textTracks) {
        follow.hidden=false;
        follow.addEventListener('click',()=>{
            if (!line.hidden) return closeText();
            line.hidden=false;
            follow.setAttribute('aria-pressed','true');
            followText();
        });
        for (const event of ['timeupdate','playing','seeked','ended']) film.addEventListener(event,followText);
        english.addEventListener('load',followText);
        english.addEventListener('error',()=>{
            closeText();
            follow.hidden=true;
            notice.textContent='Captions unavailable. Read the full walkthrough below.';
        });
    }
    film.querySelector('source').addEventListener('error', showError);
    film.addEventListener('timeupdate', markChapter);
    film.addEventListener('seeking', markChapter);
    for (const item of chapters) {
        item.addEventListener('click', async () => {
            try {
                film.currentTime = Number(item.dataset.start);
                await film.play();
                notice.textContent = '';
                const box = film.getBoundingClientRect();
                if (box.top < 0 || box.bottom > innerHeight) {
                    film.scrollIntoView({block: 'nearest'});
                }
            } catch (error) {
                if (error.name !== 'AbortError' && !menu.hidden) {
                    notice.textContent = 'Select Play in the video controls, or read the steps below.';
                }
            }
        });
    }
    markChapter();
    menu.hidden = false;
}
