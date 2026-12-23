.pragma library

// How much a widget of a size shows.

var Detail = {
    PHOTO: "photo",   // small: the photo alone
    DATE: "date",     // medium: with the date and the buttons that fit
    FULL: "full"      // large: with place and people
};

// From these sizes on, in grid units
const MEDIUM = { width: 12, height: 9 };
const LARGE = { width: 18, height: 12 };
// The setup needs this much; a smaller widget opens it in a window.
const SETUP = { width: 16, height: 14 };

function detailFor(width, height, gridUnit) {
    const reaches = function(size) {
        return width >= size.width * gridUnit && height >= size.height * gridUnit;
    };
    if (reaches(LARGE)) {
        return Detail.FULL;
    }
    return reaches(MEDIUM) ? Detail.DATE : Detail.PHOTO;
}

function fitsSetup(width, height, gridUnit) {
    return width >= SETUP.width * gridUnit && height >= SETUP.height * gridUnit;
}
