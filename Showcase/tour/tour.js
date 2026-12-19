'use strict';
const film = document.querySelector('video');
const notice = document.getElementById('notice');
const menu = document.getElementById('chapter-menu');
const chapters = Array.from(menu.querySelectorAll('button'));
const markChapter = () => {
    const current = chapters.filter(item => Number(item.dataset.start) <= film.currentTime).pop();
    for (const item of chapters) {
        if (item === current) item.setAttribute('aria-current', 'time');
        else item.removeAttribute('aria-current');
    }
};
const showError = () => {
    menu.hidden = true;
    notice.textContent = 'Video unavailable in this browser. Try the MP4 link or read the walkthrough below.';
};
if (film.error || !film.canPlayType('video/mp4')) {
    showError();
} else {
    film.addEventListener('error', showError);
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
