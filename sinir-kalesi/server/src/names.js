// Commander names and chat: no insults, no slurs, no keyboard mashing.
// The same rules live in the game (core/name_rules.gd); both are checked
// against test/names.json.

// Matched anywhere in the normalized name (long, unambiguous stems).
const BAD_ANY = [
  "orospu", "orosbu", "orspu", "siktir", "sikeyim", "sikerim", "sikiyim", "siksok", "yarrak", "yarak",
  "dalyarak", "amcik", "aminakoy", "aminako", "amkoy", "ananisik", "ananizi", "gavat", "gotveren", "gotlek",
  "pezevenk", "kahpe", "ibne", "kaltak", "fahise", "godos", "yavsak", "serefsiz", "pust", "kavat", "sokuk",
  "salak", "gerizekali", "aptal", "dangalak", "embesil",
  "fuck", "shit", "bitch", "cunt", "nigger", "nigga", "whore", "slut", "porn", "hitler", "pussy", "penis",
  "vagina", "asshole", "faggot", "retard",
];
// Matched only as a whole word (short ones that hide inside real names).
const BAD_WORD = ["am", "amk", "amq", "aq", "mk", "oc", "got", "sik", "sikim", "sikis", "sikik", "pic", "mal",
  "bok", "nazi", "rape", "dick", "cock", "sex", "seks", "ass", "fag", "fuk"];
// Stems from BAD_ANY that are ordinary inside real words/names.
const SAFE = ["kapust", "salaka"];

const KEY_ROWS = ["qwertyuiop", "asdfghjkl", "zxcvbnm", "1234567890"];
const VOWELS = "aeıioöuüâîû";

export function normalize(s) {
  return String(s ?? "")
    .toLocaleLowerCase("tr")
    .replace(/[0]/g, "o").replace(/[1!|]/g, "i").replace(/3/g, "e").replace(/4|@/g, "a")
    .replace(/[5$]/g, "s").replace(/7/g, "t")
    .replace(/ı/g, "i").replace(/ğ/g, "g").replace(/ü/g, "u").replace(/ş/g, "s").replace(/ö/g, "o")
    .replace(/ç/g, "c").replace(/[âà]/g, "a").replace(/[îì]/g, "i").replace(/[ûù]/g, "u");
}

function collapse(s) {
  return s.replace(/(.)\1+/g, "$1");
}

// "" when the text is clean, otherwise the bad stem found.
export function badWord(text) {
  const n = normalize(text);
  const words = n.split(/[^a-z]+/).filter(Boolean);
  const glued = collapse(n.replace(/[^a-z]/g, ""));
  for (const w of words) {
    const c = collapse(w);
    if (BAD_WORD.includes(w) || BAD_WORD.includes(c)) return w;
  }
  for (const b of BAD_ANY) {
    if (!glued.includes(b)) continue;
    if (SAFE.some((s) => glued.includes(s) && s.includes(b))) continue;
    return b;
  }
  return "";
}

export function cleanName(raw) {
  let s = String(raw ?? "").replace(/[\u0000-\u001f\u007f<>]/g, "").replace(/\s+/g, " ").trim();
  if ([...s].length > 16) s = [...s].slice(0, 16).join("");
  return s;
}

// null when the name is fine, otherwise a reason in Turkish.
export function nameProblem(raw) {
  const s = cleanName(raw);
  const n = [...s].length;
  if (n < 3) return "Ad en az 3 karakter olmalı.";
  if (n > 16) return "Ad en fazla 16 karakter olabilir.";
  if (!/^[\p{L}\p{N} _.-]+$/u.test(s)) return "Adda yalnızca harf, rakam, boşluk, - _ . olabilir.";
  const letters = s.toLocaleLowerCase("tr").replace(/[^\p{L}]/gu, "");
  if ([...letters].length < 2) return "Adda en az 2 harf olmalı.";
  if (badWord(s)) return "Bu ad uygun değil. Lütfen başka bir ad seç.";
  for (const w of s.toLocaleLowerCase("tr").split(/[^\p{L}]+/u).filter((x) => [...x].length >= 3)) {
    const ch = [...w];
    const vowels = ch.filter((c) => VOWELS.includes(c)).length;
    if (vowels === 0) return "Bu ad anlamsız görünüyor (sesli harf yok).";
    if (ch.length >= 5 && vowels / ch.length < 0.2) return "Bu ad anlamsız görünüyor.";
    if (/(.)\1\1/u.test(w)) return "Aynı harf art arda üç kez olamaz.";
    if (/[^aeıioöuüâîû]{5,}/u.test(w)) return "Bu ad anlamsız görünüyor.";
    if (ch.length >= 6 && new Set(ch).size <= 2) return "Bu ad anlamsız görünüyor.";
  }
  const flat = normalize(s).replace(/[^a-z0-9]/g, "");
  for (const row of KEY_ROWS) {
    for (let i = 0; i + 4 <= row.length; i++) {
      const seq = row.slice(i, i + 4);
      if (flat.includes(seq) || flat.includes([...seq].reverse().join(""))) return "Klavye dizisi ad olamaz.";
    }
  }
  return null;
}

// Chat: bad words become stars, the rest stays.
export function cleanChat(raw) {
  let s = String(raw ?? "").replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim();
  if ([...s].length > 140) s = [...s].slice(0, 140).join("");
  return s
    .split(" ")
    .map((w) => (badWord(w) ? "*".repeat(Math.min(6, [...w].length)) : w))
    .join(" ");
}
