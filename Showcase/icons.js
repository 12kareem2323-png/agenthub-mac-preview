const paths = {
    play:'M7 4v16l13-8Z',
    forward:'M4 12h16m-7-7 7 7-7 7',
    back:'M20 12H4m7-7-7 7 7 7',
    down:'M12 4v16m-7-7 7 7 7-7',
    chevron:'m9 5 7 7-7 7',
    external:'M7 17 18 6M8 6h10v10',
    git:'M6 8v8m2 0 9-8m-2 0h4M6 2a3 3 0 1 0 0 6 3 3 0 1 0 0-6m0 14a3 3 0 1 0 0 6 3 3 0 1 0 0-6M18 2a3 3 0 1 0 0 6 3 3 0 1 0 0-6',
    mac:'M4 17V6a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v11H4Zm-3 2h22',
    phone:'M8 2h8a2 2 0 0 1 2 2v16a2 2 0 0 1-2 2H8a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2ZM10 5h4m-3 14h2',
    ipad:'M5 2h14a2 2 0 0 1 2 2v16a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2Zm5 17h4',
    folder:'M4 5h5l3 3h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2ZM3 10h18',
    inbox:'M2 13 6 5h12l4 8v5a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2v-5Zm0 0h6l2 3h4l2-3h6',
    cpu:'M7 5h10a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2Zm2 4h6v6H9zM8 2v3m4-3v3m4-3v3M8 19v3m4-3v3m4-3v3M2 8h3m-3 4h3m-3 4h3m14-8h3m-3 4h3m-3 4h3',
    person:'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20Zm0 4a3.2 3.2 0 1 0 0 6.4A3.2 3.2 0 1 0 12 6Zm-6.5 13a6.9 6.9 0 0 1 13 0',
    undo:'M4 4v6h6M4 10a8.5 8.5 0 1 1 1 7',
    lock:'M6 10h12a2 2 0 0 1 2 2v7a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-7a2 2 0 0 1 2-2Zm1 0V7a5 5 0 1 1 10 0v3M12 14v3',
    search:'M10 3a7 7 0 1 0 0 14 7 7 0 1 0 0-14Zm5 12 6 6',
    zoom:'M10 3a7 7 0 1 0 0 14 7 7 0 1 0 0-14Zm5 12 6 6M7 10h6M10 7v6',
    x:'M5 5l14 14M5 19 19 5',
    wallet:'M4 7h15a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H5a3 3 0 0 1-3-3V7a2 2 0 0 1 2-2l12-3 1 5m4 4h-5a3 3 0 0 0 0 6h5m-4-3h.1',
    atlas:'m2 19 8-14 6 10 2-4 4 8H2Zm6-10 2 2 2-2',
    code:'m6 7-5 5 5 5M18 7l5 5-5 5M14 4l-4 16',
    edit:'m3 17 13-13q2-2 4 0t0 4L7 21H3zm11-11 4 4',
    bubble:'M5 4h14a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2h-8l-5 4v-4H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2Z',
    check:'m4 12 5 5L20 6',
    flag:'M5 22V4c5-6 9 5 15 0v10c-6 5-10-6-15 0',
    light:'M9 18c0-5-4-4-4-9a7 7 0 1 1 14 0c0 5-4 4-4 9H9Zm1 4h4'
};
function icon(name) {
    if (!Object.hasOwn(paths,name)) throw Error('Unknown icon');
    return '<svg class="i" width="20" height="20" aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="'+paths[name]+'"/></svg>';
}
