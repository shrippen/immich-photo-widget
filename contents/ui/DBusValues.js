.pragma library

// What D-Bus answers: a boolean, as it is or wrapped as { value: … }. Nothing else is true.
function isTrue(value) {
    return (typeof value === "object" && value !== null ? value.value : value) === true;
}
