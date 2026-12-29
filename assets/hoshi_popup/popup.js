//
//  popup.js
//  Hoshi Reader
//
//  Copyright © 2026 Manhhao.
//  Copyright © 2026 Antimony.
//  Copyright © 2023-2025 Yomitan Authors.
//  Copyright © 2021-2022 Yomichan Authors.
//  SPDX-License-Identifier: GPL-3.0-or-later
//

const KANJI_RANGE = '\u4E00-\u9FFF\u3400-\u4DBF\uF900-\uFAFF\u3005';
const KANJI_PATTERN = new RegExp(`[${KANJI_RANGE}]`);
const KANJI_SEGMENT_PATTERN = new RegExp(`[${KANJI_RANGE}]+|[^${KANJI_RANGE}]+`, 'g');
const KANA_PATTERN = /[\u3040-\u30FF\uFF66-\uFF9F]/;
const DEFAULT_HARMONIC_RANK = '9999999';
const SMALL_KANA_SET = new Set('ぁぃぅぇぉゃゅょゎァィゥェォャュョヮ');
const NUMERIC_TAG = /^\d+$/;
// this might not cover every tag
const POS_TAGS = new Set(['n', 'adj-i', 'adj-na', 'adj-no', 'v1', 'vk', 'vs', 'vs-i', 'vs-s', 'vz', 'vi', 'vt']);
let audioUrls = {};
let audioSourceResults = {};
let lastSelection = '';
let currentDictionaryMedia = null;
let selectedDictionaries = {};
let nextDictionaryStyleScope = 0;
const dictionaryStyleElements = new Set();

function hasPopupTextSelection() {
    const selection = window.getSelection?.();
    return !!selection && !selection.isCollapsed && selection.toString().trim().length > 0;
}

function rememberPopupTextSelection() {
    const selection = window.getSelection?.();
    const selectedText = !selection || selection.isCollapsed ? '' : selection.toString();
    if (selectedText.trim().length === 0) {
        return '';
    }
    lastSelection = selectedText;
    return selectedText;
}

// Hoshi scopes dictionary styles with CSS nesting. Some Windows installations
// still use a WebView2 runtime old enough to reject the entire nested block,
// leaving gaiji at their 100em fallback size and native details markers visible.
// Scope selectors through the long-established CSSOM instead, which keeps broad
// dictionary rules isolated without requiring CSS nesting support.
function splitCssSelectorList(selectorText) {
    const selectors = [];
    let start = 0;
    let quote = '';
    let escaped = false;
    let parentheses = 0;
    let brackets = 0;

    for (let index = 0; index < selectorText.length; index++) {
        const character = selectorText[index];
        if (escaped) {
            escaped = false;
            continue;
        }
        if (character === '\\') {
            escaped = true;
            continue;
        }
        if (quote) {
            if (character === quote) quote = '';
            continue;
        }
        if (character === '"' || character === "'") {
            quote = character;
            continue;
        }
        if (character === '(') parentheses++;
        else if (character === ')') parentheses--;
        else if (character === '[') brackets++;
        else if (character === ']') brackets--;
        else if (character === ',' && parentheses === 0 && brackets === 0) {
            selectors.push(selectorText.slice(start, index).trim());
            start = index + 1;
        }
    }
    selectors.push(selectorText.slice(start).trim());
    return selectors.filter(Boolean);
}

function scopedCssSelector(selector, scopeSelector) {
    if (selector === ':root' || selector === 'html' || selector === 'body') {
        return scopeSelector;
    }
    if (selector.startsWith('&')) {
        return `${scopeSelector}${selector.slice(1)}`;
    }
    return `${scopeSelector} ${selector}`;
}

function scopeDictionaryStyleRules(rules, scopeSelector) {
    for (const rule of [...rules]) {
        if (rule.type === 1 && typeof rule.selectorText === 'string') { // CSSRule.STYLE_RULE
            const selectors = splitCssSelectorList(rule.selectorText);
            try {
                rule.selectorText = selectors
                    .map(selector => scopedCssSelector(selector, scopeSelector))
                    .join(', ');
            } catch {
                // A selector the current engine can parse but not rewrite must
                // not affect definitions from other dictionaries.
                rule.style.cssText = '';
            }
        } else if (rule.cssRules) {
            // Recurse through grouping rules such as @media and @supports, but
            // not through style rules containing native CSS nesting.
            scopeDictionaryStyleRules(rule.cssRules, scopeSelector);
        }
    }
}

function dictionaryStyle(name) {
    const css = window.dictionaryStyles?.[name];
    return typeof css === 'string' ? css : '';
}

function installScopedDictionaryStyle(dictWrapper, css) {
    if (!css.trim()) return;

    const scope = String(++nextDictionaryStyleScope);
    const scopeSelector = `[data-hoshi-dictionary-scope="${scope}"]`;
    dictWrapper.setAttribute('data-hoshi-dictionary-scope', scope);

    const style = el('style', {
        'data-hoshi-dictionary-style': '',
        textContent: css,
    });
    // A style element must be connected before older WebViews expose its
    // CSSStyleSheet. Keep it in <head>; resetDictionaryStyles removes it when
    // Flutter replaces the popup results.
    document.head.appendChild(style);
    dictionaryStyleElements.add(style);
    if (style.sheet) {
        scopeDictionaryStyleRules(style.sheet.cssRules, scopeSelector);
    }
}

function resetDictionaryStyles() {
    dictionaryStyleElements.forEach(style => style.remove());
    dictionaryStyleElements.clear();
    nextDictionaryStyleScope = 0;
}

function el(tag, props = {}, children = []) {
    const element = document.createElement(tag);
    for (const [key, value] of Object.entries(props)) {
        if (key in element) {
            element[key] = value;
        } else {
            element.setAttribute(key, value);
        }
    }
    
    if (children.length) {
        element.append(...children);
    }
    
    return element;
}

function svgEl(tag, props = {}, children = []) {
    const element = document.createElementNS('http://www.w3.org/2000/svg', tag);
    for (const [key, value] of Object.entries(props)) {
        element.setAttribute(key, value);
    }
    if (children.length) {
        element.append(...children);
    }
    return element;
}

function createAudioIcon() {
    return svgEl('svg', {
        class: 'slot-icon audio-icon',
        viewBox: '0 0 24 24',
        'aria-hidden': 'true',
        focusable: 'false'
    }, [
        svgEl('path', { class: 'audio-speaker-body', d: 'M3 9v6h4l5 4V5L7 9H3z' }),
        svgEl('path', { class: 'audio-wave', d: 'M16 8.5a5 5 0 0 1 0 7' }),
        svgEl('path', { class: 'audio-wave', d: 'M19 5a9 9 0 0 1 0 14' })
    ]);
}

function createPlusIcon() {
    return svgEl('svg', {
        class: 'slot-icon plus-icon',
        viewBox: '0 0 23 23',
        'aria-hidden': 'true',
        focusable: 'false'
    }, [
        svgEl('path', { class: 'plus-line', d: 'M10 3h3v17h-3zM3 10h17v3H3z' })
    ]);
}

function createDuplicateIcon() {
    return svgEl('svg', {
        class: 'slot-icon duplicate-icon',
        viewBox: '0 0 24 24',
        'aria-hidden': 'true',
        focusable: 'false'
    }, [
        svgEl('path', {
            class: 'duplicate-line',
            d: 'M4 4h16v16H4zM12 7v10M7 12h10'
        })
    ]);
}

function createBrowseIcon() {
    return svgEl('svg', {
        class: 'slot-icon browse-icon',
        viewBox: '0 0 24 24',
        'aria-hidden': 'true',
        focusable: 'false'
    }, [
        svgEl('path', {
            class: 'browse-line',
            d: 'M3 5h18v14H3zM3 9h18M8 9v10'
        })
    ]);
}

function toHiragana(text) {
    return text.replace(/[\u30A1-\u30F6]/g, ch => String.fromCharCode(ch.charCodeAt(0) - 0x60));
}

function toKebabCase(str) {
    return str.replace(/([A-Z])/g, (_, c, i) => (i ? '-' : '') + c.toLowerCase());
}

// https://github.com/yomidevs/yomitan/blob/c0abb9e98a15aeb6b6f8f6e2d91fe5e54240b54a/ext/js/language/ja/japanese.js#L332
function isStringPartiallyJapanese(str) {
    if (!str) {
        return false;
    }
    const isCodePointJapanese = window.hoshiLanguageUtilities?.ja?.isCodePointJapanese;
    for (const c of str) {
        if (isCodePointJapanese?.(c.codePointAt(0))) {
            return true;
        }
    }
    return false;
}

// https://github.com/yomidevs/yomitan/blob/c0abb9e98a15aeb6b6f8f6e2d91fe5e54240b54a/ext/js/language/zh/chinese.js#L54

function isStringPartiallyChinese(text) {
    if (!text) {
        return false;
    }
    return KANJI_PATTERN.test(text) || /[\u3100-\u312F\u31A0-\u31BF]/.test(text);
}

// https://github.com/yomidevs/yomitan/blob/c0abb9e98a15aeb6b6f8f6e2d91fe5e54240b54a/ext/js/language/text-utilities.js#L28
function getLanguageFromText(text, language) {
    const partiallyJapanese = isStringPartiallyJapanese(text);
    const partiallyChinese = isStringPartiallyChinese(text);
    if (!['zh', 'yue'].includes(language ?? '')) {
        if (partiallyJapanese) {
            return 'ja';
        }
        if (partiallyChinese) {
            return 'zh';
        }
    }
    return language ?? null;
}

function openExternalLink(url) {
    webkit.messageHandlers.openLink.postMessage(url);
}

function showDescription(element) {
    const description = element.getAttribute('data-description');
    if (!description) {
        return;
    }
    const overlay = document.querySelector('.overlay');
    document.querySelector('.overlay-content').textContent = description;
    overlay.style.display = 'block';
}

function closeOverlay() {
    document.querySelector('.overlay').style.display = 'none';
}

// https://github.com/yomidevs/yomitan/blob/c24d4c9b39ceec1b5fd133df774c41972e9ebbdc/ext/js/language/ja/japanese.js#L171
function createFuriganaSegment(text, reading) {
    return {text, reading};
}

// https://github.com/yomidevs/yomitan/blob/c24d4c9b39ceec1b5fd133df774c41972e9ebbdc/ext/js/language/ja/japanese.js#L242
function getFuriganaKanaSegments(text, reading) {
    const textLength = text.length;
    const newSegments = [];
    let start = 0;
    let state = (reading[0] === text[0]);
    for (let i = 1; i < textLength; ++i) {
        const newState = (reading[i] === text[i]);
        if (state === newState) { continue; }
        newSegments.push(createFuriganaSegment(text.substring(start, i), state ? '' : reading.substring(start, i)));
        state = newState;
        start = i;
    }
    newSegments.push(createFuriganaSegment(text.substring(start, textLength), state ? '' : reading.substring(start, textLength)));
    return newSegments;
}

// https://github.com/yomidevs/yomitan/blob/c24d4c9b39ceec1b5fd133df774c41972e9ebbdc/ext/js/language/ja/japanese.js#L182
function segmentizeFurigana(reading, readingNormalized, groups, groupsStart) {
    const groupCount = groups.length - groupsStart;
    if (groupCount <= 0) {
        return reading.length === 0 ? [] : null;
    }
    
    const group = groups[groupsStart];
    const {isKana, text} = group;
    const textLength = text.length;
    if (isKana) {
        const {textNormalized} = group;
        if (textNormalized !== null && readingNormalized.startsWith(textNormalized)) {
            const segments = segmentizeFurigana(
                                                reading.substring(textLength),
                                                readingNormalized.substring(textLength),
                                                groups,
                                                groupsStart + 1,
                                                );
            if (segments !== null) {
                if (reading.startsWith(text)) {
                    segments.unshift(createFuriganaSegment(text, ''));
                } else {
                    segments.unshift(...getFuriganaKanaSegments(text, reading));
                }
                return segments;
            }
        }
        return null;
    } else {
        let result = null;
        for (let i = reading.length; i >= textLength; --i) {
            const segments = segmentizeFurigana(
                                                reading.substring(i),
                                                readingNormalized.substring(i),
                                                groups,
                                                groupsStart + 1,
                                                );
            if (segments !== null) {
                if (result !== null) {
                    // More than one way to segmentize the tail; mark as ambiguous
                    return null;
                }
                const segmentReading = reading.substring(0, i);
                segments.unshift(createFuriganaSegment(text, segmentReading));
                result = segments;
            }
            // There is only one way to segmentize the last non-kana group
            if (groupCount === 1) {
                break;
            }
        }
        return result;
    }
}

function segmentFurigana(expression, reading) {
    if (!reading || reading === expression) {
        return [[expression, '']];
    }
    
    const groups = [];
    const segmentMatches = expression.match(KANJI_SEGMENT_PATTERN) || [];
    for (const text of segmentMatches) {
        const isKana = !KANJI_PATTERN.test(text[0]);
        const textNormalized = isKana ? toHiragana(text) : null;
        groups.push({isKana, text, textNormalized});
    }
    
    const readingNormalized = toHiragana(reading);
    const segments = segmentizeFurigana(reading, readingNormalized, groups, 0);
    
    if (segments !== null) {
        return segments.map(seg => [seg.text, seg.reading]);
    }
    
    return [[expression, reading]];
}

function buildFuriganaEl(parent, expression, reading) {
    const segments = segmentFurigana(expression, reading);
    for (const [text, furigana] of segments) {
        if (furigana) {
            const ruby = el('ruby');
            appendExpressionText(ruby, text);
            ruby.appendChild(el('rt', { textContent: furigana }));
            parent.appendChild(ruby);
        } else {
            appendExpressionText(parent, text);
        }
    }
    return segments.length === 1 && segments[0][1];
}

function isKanjiCharacter(character) {
    const code = character.codePointAt(0);
    return character === '\u3005' ||
        (code >= 0x3400 && code <= 0x4dbf) ||
        (code >= 0x4e00 && code <= 0x9fff) ||
        (code >= 0xf900 && code <= 0xfaff) ||
        (code >= 0x20000 && code <= 0x2ffff) ||
        (code >= 0x30000 && code <= 0x323af);
}

function appendExpressionText(parent, text) {
    for (const character of [...text]) {
        if (!isKanjiCharacter(character)) {
            parent.appendChild(document.createTextNode(character));
            continue;
        }
        const link = el('button', {
            className: 'kanji-link',
            type: 'button',
            textContent: character,
            title: `Look up ${character}`
        });
        link.addEventListener('click', async (event) => {
            event.preventDefault();
            event.stopPropagation();
            if (hasPopupTextSelection()) return;
            await followDictionaryLink(webkit.messageHandlers.kanjiLookup, character);
        });
        parent.appendChild(link);
    }
}

function constructFuriganaPlain(expression, reading) {
    let result = '';
    for (const [text, furigana] of segmentFurigana(expression, reading)) {
        if (furigana) {
            result += `${text}[${furigana}]`;
        } else {
            // space to separate from next furigana segment, not sure if this is the correct solution
            result += `${text} `;
        }
    }
    return result;
}

// !AI SLOP! function to preprocess css
function constructDictCss(css, dictName) {
    if (!css) {
        return '';
    }
    const prefix = `.yomitan-glossary [data-dictionary="${dictName}"]`;
    const parts = [];
    let i = 0;
    while (i < css.length) {
        while (i < css.length && /\s/.test(css[i])) {
            parts.push(css[i++]);
        }
        if (css.slice(i, i + 2) === '/*') {
            const end = css.indexOf('*/', i + 2);
            if (end === -1) break;
            parts.push(css.slice(i, end + 2));
            i = end + 2;
            continue;
        }
        const bracePos = css.indexOf('{', i);
        if (bracePos === -1) break;
        const selectorPart = css.slice(i, bracePos);
        const selectors = selectorPart.split(',').map(s => {
            const trimmed = s.trim();
            if (!trimmed) return '';
            if (trimmed.startsWith('&')) {
                return s;
            }
            return `${prefix} ${trimmed}`;
        });
        parts.push(selectors.join(', '), ' {');
        i = bracePos + 1;
        let depth = 1;
        let blockStart = i;
        while (i < css.length && depth > 0) {
            if (css[i] === '{') depth++;
            else if (css[i] === '}') depth--;
            i++;
        }
        const blockContent = css.slice(blockStart, i - 1);
        if (blockContent.includes('{')) {
            let pos = 0;
            let properties = '';
            let nestedRules = '';
            while (pos < blockContent.length) {
                while (pos < blockContent.length && /\s/.test(blockContent[pos])) {
                    pos++;
                }
                if (pos >= blockContent.length) break;
                let nextSemi = blockContent.indexOf(';', pos);
                let nextBrace = blockContent.indexOf('{', pos);
                if (nextBrace !== -1 && (nextSemi === -1 || nextBrace < nextSemi)) {
                    let nestedDepth = 1;
                    let nestedEnd = nextBrace + 1;
                    while (nestedEnd < blockContent.length && nestedDepth > 0) {
                        if (blockContent[nestedEnd] === '{') nestedDepth++;
                        else if (blockContent[nestedEnd] === '}') nestedDepth--;
                        nestedEnd++;
                    }
                    nestedRules += blockContent.slice(pos, nestedEnd);
                    pos = nestedEnd;
                } else if (nextSemi !== -1) {
                    properties += blockContent.slice(pos, nextSemi + 1);
                    pos = nextSemi + 1;
                } else {
                    properties += blockContent.slice(pos);
                    break;
                }
            }
            parts.push(properties);
            if (nestedRules) {
                parts.push(constructDictCss(nestedRules, dictName));
            }
        } else {
            parts.push(blockContent);
        }
        parts.push('}');
    }
    return parts.join('');
}

function applyTableStyles(html) {
    const tableStyle = 'table-layout:auto;border-collapse:collapse;';
    const cellStyle = 'border-style:solid;padding:0.25em;vertical-align:top;border-width:1px;border-color:currentColor;';
    const thStyle = 'font-weight:bold;' + cellStyle;
    
    return html
    .replace(/<table(?=[>\s])/g, `<table style="${tableStyle}"`)
    .replace(/<th(?=[>\s])/g, `<th style="${thStyle}"`)
    .replace(/<td(?=[>\s])/g, `<td style="${cellStyle}"`);
}

function applyImageStyles(node, imageContainer, aspectRatioSizer, imageBackground, image, filename, appearance, useEmUnits) {
    // .gloss-image-link
    node.style.cssText += 'display:inline-block;position:relative;line-height:1;max-width:100%;';
    // .gloss-image-container
    imageContainer.style.cssText += `display:inline-block;white-space:nowrap;max-width:100%;max-height:100vh;position:relative;vertical-align:top;line-height:0;overflow:hidden;font-size:${useEmUnits ? '1em' : '1px'};`;
    // .gloss-image-link[data-has-aspect-ratio=true] .gloss-image-sizer
    aspectRatioSizer.style.cssText += 'display:inline-block;width:0;vertical-align:top;font-size:0;';
    // .gloss-image-link[data-has-aspect-ratio=true] .gloss-image
    image.style.cssText += 'display:inline-block;vertical-align:top;object-fit:contain;border:none;outline:none;position:absolute;left:0;top:0;width:100%;height:100%;';
    // .gloss-image-background, set image url directly
    if (appearance === 'monochrome') {
        imageBackground.style.cssText += `--image:url("${filename}");position:absolute;left:0;top:0;width:100%;height:100%;-webkit-mask-repeat:no-repeat;-webkit-mask-position:center center;-webkit-mask-mode:alpha;-webkit-mask-size:contain;-webkit-mask-image:var(--image);mask-repeat:no-repeat;mask-position:center center;mask-mode:alpha;mask-size:contain;mask-image:var(--image);background-color:currentColor;`;
        image.style.opacity = '0';
    }
}

function getMediaFilename(dictionary, path) {
    const key = `${dictionary}\n${path}`;
    if (!currentDictionaryMedia.has(key)) {
        const extension = path.split('.').pop();
        currentDictionaryMedia.set(key, {
            dictionary,
            path,
            filename: `hoshi_dict_${currentDictionaryMedia.size}.${extension}`,
        });
    }
    return currentDictionaryMedia.get(key).filename;
}

function setStructuredContentElementStyle(element, style) {
    for (const [property, value] of Object.entries(style)) {
        if ((property === 'marginTop' || property === 'marginLeft' || property === 'marginRight' || property === 'marginBottom') && typeof value === 'number') {
            element.style[property] = `${value}em`;
        } else {
            element.style[property] = value;
        }
    }
}

const COMPACT_GLOSSARIES_ANKI = `.yomitan-glossary ul[data-sc-content="glossary"] > li:not(:first-child)::before, .yomitan-glossary .glossary-list > li:not(:first-child)::before { white-space: pre-wrap; content: " | "; display: inline; color: rgb(119, 119, 119); }
.yomitan-glossary ul[data-sc-content="glossary"] > li, .yomitan-glossary .glossary-list > li { display: inline; }
.yomitan-glossary ul[data-sc-content="glossary"], .yomitan-glossary .glossary-list { display: inline; list-style: none; padding-left: 0px; }`;

// the following two should roughly match the glossary format of yomitan and keep compatibility with notetypes like lapis
// 23.01.2026: this still has some differences
// 24.01.2026: should be a bit closer now
// 25.01.2026: fixed jmdict
// 19.02.2026: fixed jmdict legacy
// 24.03.2026: fixed compact glossaries for jmdict legacy
function constructSingleGlossaryHtml(entryIndex) {
    if (!window.lookupEntries || entryIndex >= window.lookupEntries.length) {
        return {};
    }
    
    const entry = window.lookupEntries[entryIndex];
    const glossaries = Object.create(null);
    
    let lastDict = null;
    let currentGlossary = '';
    let prevTags = null;
    const flush = () => {
        if (!lastDict) {
            return;
        }
        
        let html = `<div style="text-align: left;" class="yomitan-glossary"><ol>${currentGlossary}</ol>`;
        const css = dictionaryStyle(lastDict);
        if (css) {
            const scopedCss = constructDictCss(css, lastDict);
            const formatted = scopedCss
            .replace(/\s+/g, ' ')
            .replace(/\s*\{\s*/g, ' { ')
            .replace(/\s*\}\s*/g, ' }\n')
            .replace(/;\s*/g, '; ')
            .trim();
            html += `<style>${formatted}</style>`;
        }
        if (window.compactGlossariesAnki) {
            html += `<style>${COMPACT_GLOSSARIES_ANKI}</style>`;
        }
        html += `</div>`;
        glossaries[lastDict] = html;
        currentGlossary = '';
    };
    
    entry.glossaries.forEach(g => {
        const dictName = g.dictionary;
        const dictChanged = lastDict !== dictName;
        if (dictChanged) {
            flush();
            lastDict = dictName;
            prevTags = null;
        }
        
        const tempDiv = document.createElement('div');
        try {
            renderStructuredContent(tempDiv, JSON.parse(g.content), null, dictName, true);
        } catch {
            renderStructuredContent(tempDiv, g.content, null, dictName, true);
        }
        
        const parsedTags = parseTags(g.definitionTags).filter(tag => !NUMERIC_TAG.test(tag));
        const posTags = [...new Set(parsedTags.filter(isPartOfSpeech))].sort();
        const currentTags = JSON.stringify(posTags);
        const filteredTags = parsedTags.filter(tag => !isPartOfSpeech(tag) || !(prevTags !== null && prevTags === currentTags));
        const tags = filteredTags.length > 0 ? filteredTags.join(', ') : '';
        const content = applyTableStyles(tempDiv.innerHTML);
        let label = '';
        if (dictChanged) {
            label = tags ? `(${tags}, ${dictName})` : `(${dictName})`;
        } else {
            label = tags ? `(${tags})` : '';
        }
        currentGlossary += `<li data-dictionary="${dictName}"><i>${label}</i> <span>${content}</span></li>`;
        prevTags = currentTags;
    });
    
    flush();
    return glossaries;
}

function constructGlossaryHtml(entryIndex) {
    if (!window.lookupEntries || entryIndex >= window.lookupEntries.length) {
        return null;
    }
    
    const entry = window.lookupEntries[entryIndex];
    let glossaryItems = '';
    const styles = Object.create(null);
    let lastDict = '';
    let prevTags = null;
    let index = 0;
    
    entry.glossaries.forEach(g => {
        const dictName = g.dictionary;
        
        const tempDiv = document.createElement('div');
        try {
            renderStructuredContent(tempDiv, JSON.parse(g.content), null, dictName, true);
        } catch {
            renderStructuredContent(tempDiv, g.content, null, dictName, true);
        }
        
        index++;
        let label = '';
        const parsedTags = parseTags(g.definitionTags).filter(tag => !NUMERIC_TAG.test(tag));
        const posTags = [...new Set(parsedTags.filter(isPartOfSpeech))].sort();
        const currentTags = JSON.stringify(posTags);
        const filteredTags = parsedTags.filter(tag => !isPartOfSpeech(tag) || !(prevTags !== null && prevTags === currentTags));
        const tags = filteredTags.length > 0 ? filteredTags.join(', ') : '';
        if (dictName !== lastDict) {
            index = 1;
            lastDict = dictName;
            label = tags ? `(${index}, ${tags}, ${dictName})` : `(${index}, ${dictName})`
        }
        else {
            label = tags ? `(${index}, ${tags})` : `(${index})`
        }
        
        const content = applyTableStyles(tempDiv.innerHTML);
        glossaryItems += `<li data-dictionary="${dictName}"><i>${label}</i> <span>${content}</span></li>`;
        prevTags = currentTags;
        
        const css = dictionaryStyle(dictName);
        if (css && !styles[dictName]) {
            styles[dictName] = css;
        }
    });
    
    let stylesHtml = '';
    for (const [dictName, css] of Object.entries(styles)) {
        const scopedCss = constructDictCss(css, dictName);
        const formatted = scopedCss
        .replace(/\s+/g, ' ')
        .replace(/\s*\{\s*/g, ' { ')
        .replace(/\s*\}\s*/g, ' }\n')
        .replace(/;\s*/g, '; ')
        .trim();
        stylesHtml += `<style>${formatted}</style>`;
    }
    if (window.compactGlossariesAnki) {
        stylesHtml += `<style>${COMPACT_GLOSSARIES_ANKI}</style>`;
    }
    
    return `<div style="text-align: left;" class="yomitan-glossary"><ol>${glossaryItems}</ol>${stylesHtml}</div>`;
}

function constructFrequencyHtml(frequencies) {
    if (!frequencies || frequencies.length === 0) {
        return '';
    }
    
    let result = '<ul style="text-align: left;">';
    frequencies.forEach(freqGroup => {
        if (!freqGroup?.frequencies?.length) {
            return;
        }
        const dictName = freqGroup.dictionary || '';
        freqGroup.frequencies.forEach(freq => {
            result += `<li>${dictName}: ${freq.displayValue || freq.value}</li>`;
        });
    });
    result += '</ul>';
    return result;
}

function constructPitchPositionHtml(pitches) {
    if (!pitches?.length) {
        return '';
    }
    
    let result = '<ol>';
    pitches.forEach(pitchGroup => {
        pitchGroup.pitchPositions.forEach(pos => {
            result += `<li><span style="display:inline;"><span>[</span><span>${pos}</span><span>]</span></span></li>`;
        });
    });
    result += '</ol>';
    return result;
}

function constructPitchCategories(pitches, reading, rules) {
    if (!pitches?.length) {
        return '';
    }
    
    const verbOrAdj = isVerbOrAdjective(rules);
    const categories = [];
    pitches.forEach(pitchGroup => {
        pitchGroup.pitchPositions.forEach(pos => {
            const category = getPitchCategory(reading, pos, verbOrAdj);
            if (category && !categories.includes(category)) {
                categories.push(category);
            }
        });
    });
    return categories.join(',');
}

// https://github.com/yomidevs/yomitan/blob/d810b2f0842536d24ab82b6cd75d00841710e57b/ext/js/display/structured-content-generator.js#L64
let dictionaryMediaObserver = null;
function observeDictionaryMedia(target, load) {
    if (typeof IntersectionObserver !== 'function') {
        load();
        return;
    }
    if (!dictionaryMediaObserver) {
        dictionaryMediaObserver = new IntersectionObserver((entries, observer) => {
            for (const entry of entries) {
                if (!entry.isIntersecting) continue;
                observer.unobserve(entry.target);
                const fn = entry.target._loadDictionaryMedia;
                delete entry.target._loadDictionaryMedia;
                fn?.();
            }
        }, { root: null, rootMargin: '200px' });
    }
    target._loadDictionaryMedia = load;
    dictionaryMediaObserver.observe(target);
}

function resetDictionaryMediaObserver() {
    dictionaryMediaObserver?.disconnect();
    dictionaryMediaObserver = null;
}

function observePendingDictionaryMedia(root) {
    root.querySelectorAll?.('.gloss-image-container').forEach(target => {
        const fn = target._loadDictionaryMedia;
        if (fn) {
            observeDictionaryMedia(target, fn);
        }
    });
}

function createDefinitionImage(data, dictionary, exporting = false) {
    const {
        path,
        width = 100,
        height = 100,
        preferredWidth,
        preferredHeight,
        title,
        pixelated,
        imageRendering,
        appearance,
        background,
        collapsed,
        collapsible,
        verticalAlign,
        border,
        borderRadius,
        sizeUnits,
        data: nodeData,
    } = data;
    
    const hasPreferredWidth = (typeof preferredWidth === 'number');
    const hasPreferredHeight = (typeof preferredHeight === 'number');
    const hasDimensions = (hasPreferredWidth || hasPreferredHeight || typeof data.width === 'number' || typeof data.height === 'number');
    const invAspectRatio = (
                            hasPreferredWidth && hasPreferredHeight ?
                            preferredHeight / preferredWidth :
                            height / width
                            );
    const usedWidth = (
                       hasPreferredWidth ?
                       preferredWidth :
                       (hasPreferredHeight ? preferredHeight / invAspectRatio : width)
                       );
    
    const node = document.createElement(exporting ? 'span' : 'a');
    node.classList.add('gloss-image-link');
    if (!exporting) {
        node.target = '_blank';
        node.rel = 'noreferrer noopener';
    }
    
    const imageContainer = document.createElement('span');
    imageContainer.classList.add('gloss-image-container');
    node.appendChild(imageContainer);
    
    const aspectRatioSizer = document.createElement('span');
    aspectRatioSizer.classList.add('gloss-image-sizer');
    imageContainer.appendChild(aspectRatioSizer);
    
    const imageBackground = document.createElement('span');
    imageBackground.classList.add('gloss-image-background');
    imageContainer.appendChild(imageBackground);
    
    const overlay = document.createElement('span');
    overlay.classList.add('gloss-image-container-overlay');
    imageContainer.appendChild(overlay);
    
    node.dataset.path = path;
    node.dataset.dictionary = dictionary;
    node.dataset.hasAspectRatio = 'true';
    node.dataset.imageRendering = typeof imageRendering === 'string' ? imageRendering : (pixelated ? 'pixelated' : 'auto');
    node.dataset.appearance = typeof appearance === 'string' ? appearance : 'auto';
    node.dataset.background = typeof background === 'boolean' ? `${background}` : 'true';
    node.dataset.collapsed = typeof collapsed === 'boolean' ? `${collapsed}` : 'false';
    node.dataset.collapsible = typeof collapsible === 'boolean' ? `${collapsible}` : 'true';
    if (typeof verticalAlign === 'string') {
        node.dataset.verticalAlign = verticalAlign;
    }
    if (typeof sizeUnits === 'string') {
        node.dataset.sizeUnits = sizeUnits;
    }
    
    aspectRatioSizer.style.paddingTop = `${invAspectRatio * 100}%`;
    
    if (typeof border === 'string') { imageContainer.style.border = border; }
    if (typeof borderRadius === 'string') { imageContainer.style.borderRadius = borderRadius; }
    imageContainer.style.width = `${usedWidth}em`;
    if (typeof title === 'string') {
        imageContainer.title = title;
    }
    
    if (!exporting) {
        const embeddedImage = window.hoshiDictionaryMedia?.[dictionary]?.[path];
        const fallbackUrl = `image://?dictionary=${encodeURIComponent(dictionary)}&path=${encodeURIComponent(path)}`;
        const resolveImageUrl = async () => {
            if (typeof embeddedImage === 'string' && embeddedImage.length > 0) {
                return embeddedImage;
            }
            try {
                const dataUri = await webkit.messageHandlers.dictionaryMedia.postMessage({dictionary, path});
                if (typeof dataUri === 'string' && dataUri.length > 0) {
                    window.hoshiDictionaryMedia ??= {};
                    window.hoshiDictionaryMedia[dictionary] ??= {};
                    window.hoshiDictionaryMedia[dictionary][path] = dataUri;
                    return dataUri;
                }
            } catch (_) {}
            return fallbackUrl;
        };
        observeDictionaryMedia(imageContainer, () => {
            if (shouldRenderDefinitionImageToCanvas(path, appearance, usedWidth, invAspectRatio)) {
                resolveImageUrl().then((imageUrl) => {
                    imageContainer.appendChild(createDefinitionImageCanvas(imageUrl, nodeData?.alt || title || '', (canvas, sourceImage) => {
                        renderDefinitionImageToCanvas(canvas, sourceImage, usedWidth, invAspectRatio, appearance);
                    }));
                });
            } else {
                const img = document.createElement('img');
                img.classList.add('gloss-image');
                img.alt = nodeData?.alt || title || '';
                if (!hasDimensions) {
                    img.addEventListener('load', () => {
                        imageContainer.style.width = `${Math.min(img.naturalWidth, window.innerWidth - 20)}px`;
                        aspectRatioSizer.style.paddingTop = `${(img.naturalHeight / img.naturalWidth) * 100}%`;
                    }, {once: true});
                } else if (!hasPreferredWidth && !hasPreferredHeight && sizeUnits === 'em') {
                    img.addEventListener('load', () => {
                        const aspectRatio = img.naturalHeight / img.naturalWidth;
                        const widthEm = typeof data.width === 'number' ? data.width : data.height / aspectRatio;
                        imageContainer.style.width = `${widthEm}em`;
                        aspectRatioSizer.style.paddingTop = `${aspectRatio * 100}%`;
                    }, {once: true});
                }
                imageContainer.appendChild(img);
                resolveImageUrl().then((imageUrl) => { img.src = imageUrl; });
            }
        });
    } else {
        const alt = nodeData?.alt || title || '';
        const filename = (window.useAnkiConnect || window.embedMedia) ? getMediaFilename(dictionary, path) : null;
        const image = document.createElement(filename ? 'img' : 'span');
        image.classList.add('gloss-image');
        if (filename) {
            image.alt = alt;
            image.src = filename;
            if (sizeUnits === 'em') {
                const emSize = 14;
                const scaleFactor = 2 * window.devicePixelRatio;
                image.width = usedWidth * emSize * scaleFactor;
            } else {
                image.width = usedWidth;
            }
            image.height = image.width * invAspectRatio;
            applyImageStyles(node, imageContainer, aspectRatioSizer, imageBackground, image, filename, appearance, sizeUnits === 'em');
        } else {
            image.textContent = alt;
        }
        imageContainer.appendChild(image);
    }
    return node;
}

// ai slop
function shouldRenderDefinitionImageToCanvas(path, appearance, usedWidth, invAspectRatio) {
    return /\.svg$/i.test(path) && appearance === 'monochrome' && usedWidth <= 4 && (usedWidth * invAspectRatio) <= 4;
}

function createDefinitionImageCanvas(imageUrl, alt, onLoad) {
    const canvas = document.createElement('canvas');
    canvas.classList.add('gloss-image');
    canvas.setAttribute('role', 'img');
    canvas.setAttribute('aria-label', alt);
    
    const sourceImage = new Image();
    sourceImage.addEventListener('load', () => {
        onLoad(canvas, sourceImage);
    }, {once: true});
    sourceImage.src = imageUrl;
    
    return canvas;
}

function renderDefinitionImageToCanvas(canvas, image, usedWidth, invAspectRatio, appearance) {
    const emSize = Number.parseFloat(getComputedStyle(document.documentElement).fontSize);
    const scaleFactor = Math.ceil(window.devicePixelRatio * 2);
    const pixelWidth = Math.round(usedWidth * emSize * scaleFactor);
    const pixelHeight = Math.round(usedWidth * emSize * invAspectRatio * scaleFactor);
    const maxCanvasSize = 256;
    const scale = Math.min(
                           1,
                           maxCanvasSize / Math.max(pixelWidth, pixelHeight),
                           Math.sqrt((maxCanvasSize * maxCanvasSize) / (pixelWidth * pixelHeight))
                           );
    
    canvas.style.width = '100%';
    canvas.style.height = '100%';
    canvas.width = Math.round(pixelWidth * scale);
    canvas.height = Math.round(pixelHeight * scale);
    
    const context = canvas.getContext('2d');
    if (!context) {
        return;
    }
    
    context.clearRect(0, 0, canvas.width, canvas.height);
    context.drawImage(image, 0, 0, canvas.width, canvas.height);
    
    if (appearance === 'monochrome') {
        context.globalCompositeOperation = 'source-in';
        context.fillStyle = window.matchMedia?.('(prefers-color-scheme: dark)')?.matches ? '#ffffff' : '#000000';
        context.fillRect(0, 0, canvas.width, canvas.height);
        context.globalCompositeOperation = 'source-over';
    }
}

// https://github.com/yomidevs/yomitan/blob/c0abb9e98a15aeb6b6f8f6e2d91fe5e54240b54a/ext/js/data/anki-note-data-creator.js#L177-L221
function getFrequencyHarmonicRank(frequencies) {
    if (!frequencies || frequencies.length === 0) {
        return DEFAULT_HARMONIC_RANK;
    }
    
    const values = [];
    const seenDictionaries = new Set();
    frequencies.forEach(freqGroup => {
        const dictionary = freqGroup?.dictionary;
        if (dictionary && seenDictionaries.has(dictionary)) {
            return;
        }
        if (dictionary) {
            seenDictionaries.add(dictionary);
        }
        
        const firstFreq = freqGroup?.frequencies?.[0];
        if (!firstFreq) {
            return;
        }
        
        const displayValue = firstFreq.displayValue;
        if (displayValue != null) {
            const match = String(displayValue).match(/^\d+/);
            if (match) {
                const parsed = Number.parseInt(match[0], 10);
                if (parsed > 0) {
                    values.push(parsed);
                    return;
                }
            }
        }
        
        const val = firstFreq.value;
        if (val && val > 0) {
            values.push(val);
        }
    });
    
    if (values.length === 0) {
        return DEFAULT_HARMONIC_RANK;
    }
    
    const sumOfReciprocals = values.reduce((sum, val) => sum + (1 / val), 0);
    return String(Math.floor(values.length / sumOfReciprocals));
}

async function mineEntry(expression, reading, frequencies, pitches, rules, matched, entryIndex, popupSelectionText, allowDuplicate = false) {
    const idx = entryIndex || 0;
    const furiganaPlain = constructFuriganaPlain(expression, reading);
    currentDictionaryMedia = new Map();
    const glossary = constructGlossaryHtml(idx);
    const freqHarmonicRank = getFrequencyHarmonicRank(frequencies);
    const frequenciesHtml = constructFrequencyHtml(frequencies);
    const singleGlossaries = constructSingleGlossaryHtml(idx);
    const dictionaryMedia = currentDictionaryMedia;
    currentDictionaryMedia = null;
    const glossaryFirst = Object.values(singleGlossaries)[0] || '';
    const pitchPositions = constructPitchPositionHtml(pitches);
    const pitchCategories = constructPitchCategories(pitches, reading, rules);
    
    const audioKey = audioCacheKey({ expression, reading: reading || expression });
    if (!audioUrls[audioKey] && window.audioSources?.length && window.needsAudio) {
        audioUrls[audioKey] = await fetchAudioUrl(expression, reading || expression);
    }
    
    const audio = audioUrls[audioKey] || '';
    
    return await webkit.messageHandlers.mineEntry.postMessage({
        expression,
        reading,
        matched,
        furiganaPlain,
        frequenciesHtml,
        freqHarmonicRank,
        glossary,
        glossaryFirst,
        singleGlossaries: JSON.stringify(singleGlossaries),
        pitchPositions,
        pitchCategories,
        popupSelectionText,
        allowDuplicate,
        audio,
        selectedDictionary: selectedDictionaries[idx]?.name || '',
        dictionaryMedia: JSON.stringify([...dictionaryMedia.values()])
    });
}

function renderStructuredContent(parent, node, language = null, dictName = null, exporting = false) {
    if (typeof node === 'string') {
        node.split(/\r?\n/).forEach((line, i) => {
            if (i > 0) {
                parent.appendChild(document.createElement('br'));
            }
            if (line) {
                if (!language && !parent.hasAttribute('lang')) {
                    const detected = getLanguageFromText(line, language);
                    if (detected) {
                        parent.setAttribute('lang', detected);
                    }
                }
                parent.appendChild(document.createTextNode(line));
            }
        });
        return;
    }
    
    if (Array.isArray(node)) {
        const isStringArray = node.every(item => typeof item === 'string');
        const insideSpan = parent.tagName === 'SPAN';
        if (isStringArray && node.length > 1 && !insideSpan) {
            const ul = document.createElement('ul');
            ul.classList.add('glossary-list');
            node.forEach(child => {
                const li = document.createElement('li');
                li.appendChild(document.createTextNode(child));
                ul.appendChild(li);
            });
            parent.appendChild(ul);
            return;
        }
        
        const items = node.map(item =>
                               item?.type === 'structured-content' ? item.content : item
                               );
        const isLinkArray = items.every(item => item?.tag === 'a');
        if (isLinkArray && node.length > 1) {
            const ul = document.createElement('ul');
            ul.classList.add('glossary-list');
            node.forEach(child => {
                const li = document.createElement('li');
                renderStructuredContent(li, child, language, dictName, exporting);
                ul.appendChild(li);
            });
            parent.appendChild(ul);
            return;
        }
        
        node.forEach(child => renderStructuredContent(parent, child, language, dictName, exporting));
        return;
    }
    
    if (!node || typeof node !== 'object') {
        return;
    }

    if (!Array.isArray(node) && Array.isArray(node.value) && ('Count' in node || Object.keys(node).length === 1)) {
        renderStructuredContent(parent, node.value, language, dictName, exporting);
        return;
    }
    
    if (node.type === 'structured-content') {
        const container = document.createElement('span');
        container.classList.add('structured-content');
        parent.appendChild(container);
        renderStructuredContent(container, node.content, language, dictName, exporting);
        return;
    }
    
    if (node.type === 'image' || node.tag === 'img') {
        parent.appendChild(createDefinitionImage(node, dictName, exporting));
        return;
    }
    
    const tagName = node.tag || 'span';
    const element = document.createElement(tagName);
    element.classList.add(`gloss-sc-${tagName}`);
    let nextLanguage = language;
    
    if (node.href) {
        element.setAttribute('href', node.href);
        const isExternal = /^https?:\/\//i.test(node.href);
        element.onclick = async (e) => {
            e.preventDefault();
            e.stopPropagation();
            if (hasPopupTextSelection()) {
                return;
            }
            lastSelection = '';
            if (isExternal) {
                openExternalLink(node.href);
            } else {
                const i = node.href.indexOf('?');
                const query = i < 0 ? null : new URLSearchParams(node.href.slice(i + 1)).get('query');
                if (query) await followDictionaryLink(webkit.messageHandlers.lookupRedirect, query);
            }
        };
    }
    
    if (node.title) {
        element.setAttribute('title', node.title);
    }
    
    if (node.lang) {
        element.setAttribute('lang', node.lang);
        nextLanguage = node.lang;
    }
    
    if (node.data) {
        // this is necessary to fix formatting in dicts like daijisen
        for (const [k, v] of Object.entries(node.data)) {
            const isCJK = /^[\u3000-\u9FFF\uF900-\uFAFF]/.test(k);
            element.setAttribute(`data-sc${isCJK ? '' : '-'}${toKebabCase(k)}`, v);
        }
    }
    
    if (node.style) {
        setStructuredContentElementStyle(element, node.style);
    }
    
    if (node.content) {
        renderStructuredContent(element, node.content, nextLanguage, dictName, exporting);
    }
    
    if (node.colSpan) {
        element.setAttribute('colspan', node.colSpan);
    }
    
    if (node.rowSpan) {
        element.setAttribute('rowspan', node.rowSpan);
    }
    
    if (tagName === 'table') {
        const container = document.createElement('div');
        container.classList.add('gloss-sc-table-container');
        container.appendChild(element);
        parent.appendChild(container);
        return;
    }
    
    parent.appendChild(element);
}

function isPartOfSpeech(tag) {
    return POS_TAGS.has(tag) || tag.startsWith('v5');
}

function parseTags(raw) {
    return (raw || '').split(' ').filter(Boolean);
}

function createGlossaryTags(tags, className = 'glossary-tags') {
    if (!tags?.length) {
        return null;
    }
    return el('div', { className }, tags.map(tag => el('span', { className: 'glossary-tag', textContent: tag })));
}

function createDeinflectionTag(tag) {
    return el('span', {
        className: 'deinflection-tag',
        textContent: tag.name,
        'data-description': tag.description,
        onclick() {
            showDescription(this);
        }
    });
}

function createFrequencyGroup(freqGroup) {
    const values = freqGroup.frequencies.map(f => f.displayValue || f.value).join(', ');
    return el('span', { className: 'frequency-group', 'data-details': freqGroup.dictionary }, [
        el('span', { className: 'frequency-dict-label', textContent: freqGroup.dictionary }),
        el('span', { className: 'frequency-values', textContent: values })
    ]);
}

function createHarmonicFrequencyTag(frequencies) {
    const rank = getFrequencyHarmonicRank(frequencies);
    return el('span', { className: 'frequency-group harmonic-frequency' }, [
        el('span', { className: 'frequency-dict-label', textContent: 'Average' }),
        el('span', { className: 'frequency-values', textContent: rank })
    ]);
}

// https://github.com/yomidevs/yomitan/blob/c24d4c9b39ceec1b5fd133df774c41972e9ebbdc/ext/js/language/ja/japanese.js#L350
function isMoraPitchHigh(moraIndex, pitchAccentValue) {
    switch (pitchAccentValue) {
        case 0: return (moraIndex > 0);
        case 1: return (moraIndex < 1);
        default: return (moraIndex > 0 && moraIndex < pitchAccentValue);
    }
}

// https://github.com/yomidevs/yomitan/blob/c24d4c9b39ceec1b5fd133df774c41972e9ebbdc/ext/js/language/ja/japanese.js#L406
function getKanaMorae(text) {
    const morae = [];
    let i;
    for (const c of text) {
        if (SMALL_KANA_SET.has(c) && (i = morae.length) > 0) {
            morae[i - 1] += c;
        } else {
            morae.push(c);
        }
    }
    return morae;
}

// this might be unreliable
function isVerbOrAdjective(rules) {
    return rules?.some(tag => tag.startsWith('v') || tag.startsWith('adj-i')) ?? false;
}

// https://github.com/yomidevs/yomitan/blob/c24d4c9b39ceec1b5fd133df774c41972e9ebbdc/ext/js/language/ja/japanese.js#L366
function getPitchCategory(reading, pitchAccentValue, verbOrAdjective = false) {
    if (pitchAccentValue === 0) {
        return 'heiban';
    }
    if (verbOrAdjective) {
        return pitchAccentValue > 0 ? 'kifuku' : null;
    }
    if (pitchAccentValue === 1) {
        return 'atamadaka';
    }
    if (pitchAccentValue > 1) {
        const moraCount = getKanaMorae(reading).length;
        return pitchAccentValue >= moraCount ? 'odaka' : 'nakadaka';
    }
    return null;
}

// https://github.com/yomidevs/yomitan/blob/c24d4c9b39ceec1b5fd133df774c41972e9ebbdc/ext/js/display/pronunciation-generator.js#L38
function createPitchHtml(reading, pitchValue) {
    const morae = getKanaMorae(reading);
    const container = el('span', { className: 'pronunciation-text' });
    
    for (let i = 0; i < morae.length; i++) {
        const mora = morae[i];
        const isHigh = isMoraPitchHigh(i, pitchValue);
        const isHighNext = isMoraPitchHigh(i + 1, pitchValue);
        
        const moraSpan = el('span', {
            className: 'pronunciation-mora',
            'data-pitch': isHigh ? 'high' : 'low',
            'data-pitch-next': isHighNext ? 'high' : 'low',
            textContent: mora
        });
        
        moraSpan.appendChild(el('span', { className: 'pronunciation-mora-line' }));
        container.appendChild(moraSpan);
    }
    
    return container;
}

function createPronunciationGraphHtml(morae, downstep) {
    const points = [];
    const dots = [];
    morae.forEach((_, index) => {
        const high = isMoraPitchHigh(index, downstep);
        const highNext = isMoraPitchHigh(index + 1, downstep);
        const x = index * 50 + 25;
        const y = high ? 25 : 75;
        points.push(`${x} ${y}`);
        dots.push(high && !highNext
            ? `<circle style="fill:none;stroke-width:5;stroke:currentColor;" cx="${x}" cy="${y}" r="15"/><circle style="fill:currentColor;" cx="${x}" cy="${y}" r="5"/>`
            : `<circle style="stroke-width:5;fill:currentColor;stroke:currentColor;" cx="${x}" cy="${y}" r="15"/>`);
    });
    const tailX = morae.length * 50 + 25;
    const tailY = isMoraPitchHigh(morae.length, downstep) ? 25 : 75;
    const last = points[points.length - 1];
    return `<svg xmlns="http://www.w3.org/2000/svg" style="display:inline-block;vertical-align:middle;height:1.5em;" focusable="false" viewBox="0 0 ${50 * (morae.length + 1)} 100" data-downstep="${downstep}"><path style="fill:none;stroke-width:5;stroke:currentColor;" d="M${points.join(' L')}"/><path style="fill:none;stroke-width:5;stroke:currentColor;stroke-dasharray:5 5;" d="M${last} L${tailX} ${tailY}"/>${dots.join('')}<path style="fill:none;stroke-width:5;stroke:currentColor;" d="M0 13 L15 -13 L-15 -13 Z" transform="translate(${tailX},${tailY})"/></svg>`;
}

function createPitchGroup(pitchData, reading) {
    const container = el('div', { className: 'pitch-group', 'data-details': pitchData.dictionary });
    container.appendChild(el('span', { className: 'pitch-dict-label', textContent: pitchData.dictionary }));
    
    const list = el('ul', { className: 'pitch-entries' });
    pitchData.pitchPositions.forEach((pitch) => {
        const li = el('li');
        if (window.showPitchText !== false) {
            li.appendChild(createPitchHtml(reading, pitch));
            const morae = getKanaMorae(reading || '');
            if (morae.length && Number.isInteger(pitch) && pitch >= 0) {
                const graph = el('span', { className: 'pitch-graph' });
                graph.innerHTML = createPronunciationGraphHtml(morae, pitch);
                graph.setAttribute('aria-hidden', 'true');
                li.appendChild(graph);
            }
        }
        if (window.showPitchNumber !== false) li.appendChild(document.createTextNode(` [${pitch}]`));
        list.appendChild(li);
    });
    if (window.showPitchText !== false) pitchData.transcriptions.forEach((transcription) => {
        const li = el('li');
        li.appendChild(document.createTextNode(transcription));
        list.appendChild(li);
    });
    container.appendChild(list);
    
    return container;
}

function createTags(entry) {
    const { deinflectionTrace, frequencies, pitches, reading, expression } = entry;
    const hasDeinflection = deinflectionTrace?.length;
    const hasFrequencies = frequencies?.length;
    const hasPitches = pitches?.length && (window.showPitchNumber !== false || window.showPitchText !== false);
    
    if (!hasDeinflection && !hasFrequencies && !hasPitches && !window.showExpressionTags) {
        return null;
    }
    
    const container = el('div', { className: 'entry-tags' });
    
    if (window.showExpressionTags) {
        const exprRow = el('div', { className: 'tag-row expr-tag-row' });
        exprRow.appendChild(el('span', { className: 'expr-tag', textContent: expression }));
        if (reading && reading !== expression) {
            exprRow.appendChild(el('span', { className: 'expr-tag', textContent: reading }));
        }
        container.appendChild(exprRow);
    }
    
    if (hasDeinflection) {
        const deinflectionDiv = el('div', { className: 'tag-row' });
        deinflectionTrace.forEach(tag => deinflectionDiv.appendChild(createDeinflectionTag(tag)));
        container.appendChild(deinflectionDiv);
    }
    
    if (hasFrequencies) {
        if (window.harmonicFrequency) {
            const normalRow = el('div', { className: 'tag-row', style: 'display:none' });
            frequencies.forEach(freq => normalRow.appendChild(createFrequencyGroup(freq)));
            
            const harmonicRow = el('div', { className: 'tag-row' });
            harmonicRow.appendChild(createHarmonicFrequencyTag(frequencies));
            
            const toggle = () => {
                const swap = harmonicRow.style.display !== 'none';
                harmonicRow.style.display = swap ? 'none' : '';
                normalRow.style.display = swap ? '' : 'none';
                requestAnimationFrame(reportButtonRects);
            };
            
            normalRow.addEventListener('click', toggle);
            harmonicRow.addEventListener('click', toggle);
            container.appendChild(harmonicRow);
            container.appendChild(normalRow);
        } else {
            const freqContainer = el('div', { className: 'tag-row' });
            frequencies.forEach(freq => freqContainer.appendChild(createFrequencyGroup(freq)));
            container.appendChild(freqContainer);
        }
    }
    
    if (hasPitches) {
        const pitchContainer = el('div', { className: 'pitch-list' });
        if (window.deduplicatePitchAccents) {
            const seen = new Set();
            pitches.forEach(pitch => {
                const unique = pitch.pitchPositions.filter(pos => !seen.has(pos));
                const transcriptions = pitch.transcriptions;
                if (unique.length > 0 || transcriptions.length > 0) {
                    unique.forEach(pos => seen.add(pos));
                    pitchContainer.appendChild(createPitchGroup({ dictionary: pitch.dictionary, pitchPositions: unique, transcriptions }, reading));
                }
            });
        } else {
            pitches.forEach(pitch => pitchContainer.appendChild(createPitchGroup(pitch, reading)));
        }
        container.appendChild(pitchContainer);
    }
    
    return container;
}

async function fetchAudioUrl(expression, reading) {
    const sources = await resolveEntryAudioSources({ expression, reading });
    return sources[0]?.url || null;
}

async function playWordAudio(audioUrl) {
    const playHandler = window.webkit?.messageHandlers?.playWordAudio;
    if (!playHandler) {
        return false;
    }
    
    try {
        return await playHandler.postMessage({
            url: audioUrl,
            mode: window.audioPlaybackMode || 'interrupt'
        });
    } catch {
        return false;
    }
}

function resetAudioCaches() {
    audioUrls = {};
    audioSourceResults = {};
    hideAudioSourceMenu();
}
window.resetHoshiAudioCaches = resetAudioCaches;
window.resetHoshiDictionaryStyles = resetDictionaryStyles;

function audioCacheKey(entry) {
    const expression = entry?.expression || '';
    return `${expression}\u0000${entry?.reading || expression}`;
}

async function resolveEntryAudioSources(entry) {
    if (!entry || !window.audioSources?.length) { return []; }
    const key = audioCacheKey(entry);
    if (audioSourceResults[key]) { return audioSourceResults[key]; }
    let sources = [];
    try {
        sources = await webkit.messageHandlers.getTermAudioSources.postMessage({
            expression: entry.expression || '',
            reading: entry.reading || entry.expression || ''
        });
    } catch {}
    audioSourceResults[key] = Array.isArray(sources) ? sources.filter(source => source?.url) : [];
    return audioSourceResults[key];
}

function hideAudioSourceMenu() {
    document.querySelector('.audio-source-menu')?.remove();
}

function positionAudioSourceMenu(menu, x, y) {
    const margin = 6;
    const rect = menu.getBoundingClientRect();
    const left = Math.min(Math.max(margin, x), window.innerWidth - rect.width - margin);
    const top = Math.min(Math.max(margin, y), window.innerHeight - rect.height - margin);
    menu.style.left = `${Math.max(margin, left)}px`;
    menu.style.top = `${Math.max(margin, top)}px`;
}

function audioSourceMenuRow(label, onClick, disabled = false) {
    const row = el('button', {
        type: 'button',
        className: 'audio-source-menu-row',
        disabled
    });
    row.textContent = label;
    if (!disabled) {
        row.addEventListener('click', async (event) => {
            event.preventDefault();
            event.stopPropagation();
            await onClick();
        });
    }
    return row;
}

async function playResolvedAudioSource(entryIndex, url) {
    const audioSlot = getButtonSlot('audio', entryIndex);
    updateButtonSlot(audioSlot, { state: 'loading' });
    const played = await playWordAudio(url);
    updateButtonSlot(audioSlot, { state: played ? 'default' : 'error' });
    if (!played) {
        setTimeout(() => updateButtonSlot(audioSlot, { state: 'default' }), 1500);
    }
    return played;
}

async function showAudioSourceMenu(entryIndex, x, y) {
    const entry = window.lookupEntries?.[entryIndex];
    if (!entry) { return; }
    hideAudioSourceMenu();

    const menu = el('div', { className: 'audio-source-menu' }, [
        audioSourceMenuRow('Loading...', async () => {}, true)
    ]);
    document.body.appendChild(menu);
    positionAudioSourceMenu(menu, x, y);

    const sources = await resolveEntryAudioSources(entry);
    if (!menu.isConnected) { return; }
    menu.textContent = '';

    if (!sources.length) {
        menu.appendChild(audioSourceMenuRow('No audio found', async () => {}, true));
    } else {
        sources.forEach((source, index) => {
            const label = source.name || source.url || `Audio ${index + 1}`;
            menu.appendChild(audioSourceMenuRow(label, async () => {
                await playResolvedAudioSource(entryIndex, source.url);
                hideAudioSourceMenu();
            }));
        });
    }
    positionAudioSourceMenu(menu, x, y);
}

function reportButtonRects() {
    const rects = [...document.querySelectorAll('.button-slot')].map(slot => {
        const rect = slot.getBoundingClientRect();
        return {
            kind: slot.dataset.kind,
            entryIndex: Number(slot.dataset.entryIndex),
            x: rect.left + window.scrollX,
            y: rect.top + window.scrollY,
            width: rect.width,
            height: rect.height,
            state: slot.dataset.state || 'default',
            enabled: slot.dataset.enabled !== 'false'
        };
    });
    webkit.messageHandlers.buttonRects.postMessage(rects);
}

function createButtonSlot(kind, entryIndex, enabled = true) {
    const slot = el('span', {
        className: 'button-slot',
        'data-kind': kind,
        'data-entry-index': entryIndex,
        'data-enabled': String(enabled)
    });
    if (kind === 'audio') {
        slot.appendChild(createAudioIcon());
    } else if (kind === 'mine') {
        slot.appendChild(createPlusIcon());
        slot.appendChild(createDuplicateIcon());
    } else if (kind === 'browse') {
        slot.appendChild(createBrowseIcon());
    }
    return slot;
}

function getButtonSlot(kind, entryIndex) {
    return document.querySelector(`.button-slot[data-kind="${kind}"][data-entry-index="${entryIndex}"]`);
}

function updateButtonSlot(slot, changes) {
    if (!slot || !slot.isConnected) { return; }
    if ('state' in changes) { slot.dataset.state = changes.state; }
    if ('enabled' in changes) { slot.dataset.enabled = String(changes.enabled); }
    requestAnimationFrame(reportButtonRects);
}

async function refreshEntryAnkiState(entryIndex, expression) {
    const [isDuplicate, noteIds] = await Promise.all([
        webkit.messageHandlers.duplicateCheck.postMessage(expression),
        webkit.messageHandlers.duplicateNotes.postMessage(expression)
    ]);
    if (window.lookupEntries?.[entryIndex]?.expression !== expression) { return; }

    const mineSlot = getButtonSlot('mine', entryIndex);
    const browseSlot = getButtonSlot('browse', entryIndex);
    if (!mineSlot || !browseSlot) { return; }
    const ids = Array.isArray(noteIds)
        ? noteIds.map(Number).filter(Number.isFinite)
        : [];
    updateButtonSlot(mineSlot, {
        state: isDuplicate ? 'duplicate' : 'default',
        enabled: true
    });
    mineSlot.title = isDuplicate ? 'Add duplicate card' : 'Add card';
    browseSlot.dataset.noteIds = ids.join(' ');
    browseSlot.hidden = ids.length === 0;
    updateButtonSlot(browseSlot, {
        state: 'default',
        enabled: ids.length > 0
    });
}

async function playEntryAudio(entryIndex) {
    const entry = window.lookupEntries?.[entryIndex];
    if (!entry) { return; }
    const audioSlot = getButtonSlot('audio', entryIndex);
    const audioKey = audioCacheKey(entry);
    
    updateButtonSlot(audioSlot, { state: 'loading' });
    let played = false;
    if (audioUrls[audioKey]) {
        played = await playWordAudio(audioUrls[audioKey]);
    } else {
        const sources = await resolveEntryAudioSources(entry);
        for (const source of sources) {
            if (!source?.url || !await playWordAudio(source.url)) { continue; }
            audioUrls[audioKey] = source.url;
            played = true;
            break;
        }
    }
    if (played) {
        updateButtonSlot(audioSlot, { state: 'default' });
    } else {
        updateButtonSlot(audioSlot, { state: 'error' });
        setTimeout(() => updateButtonSlot(audioSlot, { state: 'default' }), 1500);
    }
}

async function mineEntryAtIndex(entryIndex) {
    const entry = window.lookupEntries?.[entryIndex];
    if (!entry) { return; }
    const { expression, reading, frequencies, pitches, rules, matched } = entry;
    const mineSlot = getButtonSlot('mine', entryIndex);
    
    const selectedText = rememberPopupTextSelection() || lastSelection;
    updateButtonSlot(mineSlot, { enabled: false });
    
    const allowDuplicate = mineSlot.dataset.state === 'duplicate';
    const wasAdded = await mineEntry(expression, reading, frequencies, pitches, rules, matched, entryIndex, selectedText, allowDuplicate);
    lastSelection = '';
    const refreshAnkiState = () => refreshEntryAnkiState(entryIndex, expression);
    
    if (wasAdded) {
        await refreshAnkiState();
    } else {
        setTimeout(refreshAnkiState, 1000);
    }
}

async function browseEntryNotes(entryIndex) {
    const slot = getButtonSlot('browse', entryIndex);
    const noteIds = String(slot?.dataset.noteIds || '')
        .split(' ')
        .map(Number)
        .filter(Number.isFinite);
    if (!noteIds.length) { return; }
    updateButtonSlot(slot, { enabled: false, state: 'loading' });
    const opened = await webkit.messageHandlers.browseNotes.postMessage(noteIds);
    updateButtonSlot(slot, { enabled: true, state: opened ? 'default' : 'error' });
    if (!opened) {
        setTimeout(() => updateButtonSlot(slot, { state: 'default' }), 1500);
    }
}

function createEntryHeader(entry, idx) {
    const { expression, reading } = entry;
    const header = el('div', { className: 'entry-header' });
    
    const expressionSpan = el('span', { className: 'expression' });
    let needsScroll = false;
    if (reading && reading !== expression) {
        needsScroll = buildFuriganaEl(expressionSpan, expression, reading);
    } else {
        appendExpressionText(expressionSpan, expression);
    }
    if (needsScroll) {
        const expressionScroll = el('div', { className: 'expression-scroll' });
        expressionScroll.appendChild(expressionSpan);
        header.appendChild(expressionScroll);
    } else {
        header.appendChild(expressionSpan);
    }
    
    const buttonsContainer = el('div', { className: 'header-buttons' });
    const mineSlot = createButtonSlot('mine', idx, false);
    mineSlot.title = 'Add card';
    buttonsContainer.appendChild(mineSlot);
    const browseSlot = createButtonSlot('browse', idx, false);
    browseSlot.hidden = true;
    browseSlot.title = 'View existing card(s) in Anki';
    buttonsContainer.appendChild(browseSlot);
    refreshEntryAnkiState(idx, expression);

    if (window.audioSources?.length) {
        buttonsContainer.appendChild(createButtonSlot('audio', idx));
    }
    
    header.appendChild(buttonsContainer);
    requestAnimationFrame(reportButtonRects);
    
    return header;
}

function createKanjiTags(tags, dictionary) {
    const container = el('div', { className: 'kanji-tags' });
    container.appendChild(el('span', {
        className: 'kanji-tag kanji-dictionary-tag',
        textContent: dictionary
    }));
    for (const tag of tags || []) {
        container.appendChild(el('span', {
            className: 'kanji-tag',
            textContent: tag.content || tag.name,
            title: tag.name || ''
        }));
    }
    return container;
}

function createKanjiList(items, className) {
    const list = el('ul', { className });
    for (const item of items || []) {
        list.appendChild(el('li', { textContent: item }));
    }
    return list;
}

function createKanjiStatGroup(title, stats) {
    if (!Array.isArray(stats) || stats.length === 0) return null;
    const section = el('section', { className: 'kanji-info-section kanji-stat-section' });
    section.appendChild(el('h3', { className: 'kanji-info-title', textContent: title }));
    const list = el('dl', { className: 'kanji-stat-list' });
    for (const stat of stats) {
        list.appendChild(el('dt', { textContent: stat.content || stat.name }));
        list.appendChild(el('dd', { textContent: stat.value }));
    }
    section.appendChild(list);
    return section;
}

function createKanjiEntry(entry) {
    const root = el('div', { className: 'entry kanji-entry' });
    const header = el('div', { className: 'kanji-entry-header' });
    header.appendChild(el('span', {
        className: 'kanji-glyph',
        textContent: entry.character || entry.expression
    }));
    header.appendChild(createKanjiTags(entry.tags, entry.dictionary));
    root.appendChild(header);

    if (entry.frequencies?.length) {
        const frequencyList = el('div', { className: 'kanji-frequency-list' });
        for (const frequency of entry.frequencies) {
            const value = frequency.displayValue ?? frequency.value;
            frequencyList.appendChild(el('span', {
                className: 'kanji-frequency',
                title: frequency.dictionary,
                textContent: `${frequency.dictionary}: ${value}`
            }));
        }
        root.appendChild(frequencyList);
    }

    const overview = el('div', { className: 'kanji-overview' });
    if (entry.definitions?.length) {
        const meanings = el('section', { className: 'kanji-info-section kanji-meanings' });
        meanings.appendChild(el('h3', { className: 'kanji-info-title', textContent: 'Meaning' }));
        meanings.appendChild(createKanjiList(entry.definitions, 'kanji-gloss-list'));
        overview.appendChild(meanings);
    }

    if (entry.onyomi?.length || entry.kunyomi?.length) {
        const readings = el('section', { className: 'kanji-info-section kanji-readings' });
        readings.appendChild(el('h3', { className: 'kanji-info-title', textContent: 'Readings' }));
        if (entry.onyomi?.length) {
            readings.appendChild(el('h4', { textContent: 'Onyomi' }));
            readings.appendChild(createKanjiList(entry.onyomi, 'kanji-reading-list kanji-readings-chinese'));
        }
        if (entry.kunyomi?.length) {
            readings.appendChild(el('h4', { textContent: 'Kunyomi' }));
            readings.appendChild(createKanjiList(entry.kunyomi, 'kanji-reading-list kanji-readings-japanese'));
        }
        overview.appendChild(readings);
    }

    const statistics = [
        ...(entry.stats?.misc || []),
        ...(entry.stats?.class || []),
        ...(entry.stats?.code || []),
        ...(entry.stats?.index || [])
    ];
    const statisticsSection = createKanjiStatGroup('Statistics', statistics);
    if (statisticsSection) overview.appendChild(statisticsSection);
    if (overview.childElementCount) root.appendChild(overview);
    return root;
}

function initialOpenDictionaries(dictNames) {
    const configuredOrder = Array.isArray(window.dictionaryOrder) ? window.dictionaryOrder : [];
    const available = new Set(dictNames);
    const ordered = [];
    for (const name of configuredOrder) {
        if (available.has(name) && !ordered.includes(name)) ordered.push(name);
    }
    for (const name of dictNames) {
        if (!ordered.includes(name)) ordered.push(name);
    }

    const mode = window.dictionaryCollapseMode || 'expand_all';
    if (mode === 'collapse_all') return new Set();
    if (mode === 'expand_first_available') {
        return new Set(ordered.length ? [ordered[0]] : []);
    }
    if (mode === 'custom') {
        const displayModes = window.dictionaryDisplayModes || {};
        const open = new Set();
        let contentOpened = false;
        for (const name of ordered) {
            const displayMode = displayModes[name] || 'fallback';
            if (displayMode === 'always_collapsed') continue;
            if (displayMode === 'always_expanded' || !contentOpened) {
                open.add(name);
                contentOpened = true;
            }
        }
        return open;
    }
    return new Set(ordered);
}

function createGlossarySection(dictName, contents, initiallyOpen, entryIdx) {
    const details = el('details', { className: 'glossary-group' });
    details.open = initiallyOpen;
    
    const summary = el('summary', { className: 'dict-label' });
    summary.appendChild(el('span', { className: 'dict-name', textContent: dictName }));
    const category = window.dictionaryCategories?.[dictName];
    if (['monolingual', 'bilingual', 'exclude'].includes(category)) {
        summary.appendChild(el('span', {
            className: 'dict-category',
            textContent: category === 'exclude' ? 'Excluded' : category[0].toUpperCase() + category.slice(1)
        }));
    }
    let timer = null, longPressed = false;
    const toggleSelection = () => {
        longPressed = true;
        const selected = selectedDictionaries[entryIdx];
        selected?.label.classList.remove('selected');
        if (selected?.name === dictName) {
            delete selectedDictionaries[entryIdx];
        } else {
            selectedDictionaries[entryIdx] = { name: dictName, label: summary };
            summary.classList.add('selected');
        }
    };
    let pressOrigin;
    summary.addEventListener('pointerdown', (event) => {
        pressOrigin = [event.clientX, event.clientY];
        longPressed = false;
        timer = setTimeout(toggleSelection, 400);
    });
    const cancel = () => { clearTimeout(timer); };
    summary.addEventListener('pointermove', event => {
        if (pressOrigin && Math.hypot(event.clientX - pressOrigin[0], event.clientY - pressOrigin[1]) > 8) cancel();
    });
    summary.addEventListener('pointerup', cancel);
    summary.addEventListener('pointercancel', cancel);
    summary.addEventListener('click', (e) => { if (longPressed) e.preventDefault(); });
    details.appendChild(summary);
    
    const dictWrapper = document.createElement('div');
    dictWrapper.setAttribute('data-dictionary', dictName);
    dictWrapper.style.color = 'var(--text-color)';
    
    const dictStyle = dictionaryStyle(dictName);
    installScopedDictionaryStyle(dictWrapper, dictStyle);
    
    const termTags = [...new Set(parseTags(contents[0]?.termTags))];
    const renderContent = (parent, content) => {
        try {
            renderStructuredContent(parent, JSON.parse(content), null, dictName);
        } catch {
            renderStructuredContent(parent, content, null, dictName);
        }
    };
    
    const termTagsRow = createGlossaryTags(termTags);
    if (termTagsRow) {
        dictWrapper.appendChild(termTagsRow);
    }
    
    if (contents.length > 1) {
        const ol = el('ol');
        let prevTags = null;
        contents.forEach((item) => {
            const li = el('li');
            const parsedTags = parseTags(item.definitionTags).filter(tag => !NUMERIC_TAG.test(tag));
            const posTags = [...new Set(parsedTags.filter(isPartOfSpeech))].sort();
            const currentTags = JSON.stringify(posTags);
            const filteredTags = parsedTags.filter(tag => !isPartOfSpeech(tag) || !(prevTags !== null && prevTags === currentTags));
            const tags = createGlossaryTags(filteredTags);
            if (tags) {
                li.appendChild(tags);
            }
            const content = el('div', { className: 'glossary-content' });
            renderContent(content, item.content);
            li.appendChild(content);
            ol.appendChild(li);
            prevTags = currentTags;
        });
        dictWrapper.appendChild(ol);
    } else {
        contents.forEach((item) => {
            const wrapper = el('div');
            const tags = createGlossaryTags(parseTags(item.definitionTags).filter(tag => !NUMERIC_TAG.test(tag)));
            if (tags) {
                wrapper.appendChild(tags);
            }
            const content = el('div', { className: 'glossary-content' });
            renderContent(content, item.content);
            wrapper.appendChild(content);
            dictWrapper.appendChild(wrapper);
        });
    }
    
    details.appendChild(dictWrapper);
    return details;
}

const backStack = [];
const forwardStack = [];
let pageRender = null;

async function followDictionaryLink(handler, query) {
    const source = pageRender;
    const count = await handler.postMessage(query);
    if (count > 0 && pageRender === source) redirect(count);
}

function reportNavigationState() {
    webkit.messageHandlers.navigationChanged.postMessage({
        canGoBack: backStack.length > 0,
        canGoForward: forwardStack.length > 0,
        historyIndex: backStack.length,
    });
}

function redirect(count) {
    backStack.push(snapshot());
    forwardStack.length = 0;
    reportNavigationState();
    window.lookupEntries = undefined;
    window.entryCount = count;
    resetAudioCaches();
    selectedDictionaries = {};
    document.getElementById('entries-container').innerHTML = '';
    reportButtonRects();
    window.renderPopup();
    requestAnimationFrame(() => {
        document.scrollingElement.scrollTop = 0;
        requestAnimationFrame(() => {
            document.scrollingElement.scrollTop = 0;
        });
    });
}

function snapshot() {
    const container = document.getElementById('entries-container');
    return {
        // A click can occur between frames of a multi-dictionary render.
        // Restore a completed page as-is, or rebuild an interrupted one.
        nodes: pageRender?.complete ? [...container.childNodes] : null,
        scrollTop: document.scrollingElement.scrollTop,
        lookupEntries: window.lookupEntries,
        entryCount: window.entryCount,
    };
}

function restore(s) {
    const container = document.getElementById('entries-container');
    resetDictionaryMediaObserver();
    pageRender = null;
    container.replaceChildren(...(s.nodes || []));
    window.lookupEntries = s.lookupEntries;
    window.entryCount = s.entryCount;
    resetAudioCaches();
    selectedDictionaries = {};
    if (s.nodes) {
        pageRender = { complete: true };
        observePendingDictionaryMedia(container);
    } else {
        window.renderPopup();
    }
    requestAnimationFrame(reportButtonRects);
    requestAnimationFrame(() => {
        document.scrollingElement.scrollTop = s.scrollTop;
    });
}

function navigate(org, to) {
    if (!org.length) {
        return;
    }
    to.push(snapshot());
    const page = org.pop();
    reportNavigationState();
    restore(page);
}
window.navigateBack = () => navigate(backStack, forwardStack);
window.navigateForward = () => navigate(forwardStack, backStack);
window.resetHoshiNavigation = () => {
    pageRender = null;
    resetDictionaryMediaObserver();
    // A reused popup may now belong to a different parent or mining context.
    selectedDictionaries = {};
    lastSelection = '';
    closeOverlay();
    backStack.length = 0;
    forwardStack.length = 0;
    reportNavigationState();
};

const MASONRY_GAP = 5;
const HAS_NATIVE_MASONRY = CSS.supports('display', 'grid-lanes');
let masonryRaf = null;
let masonryObserver = null;

function layoutMasonry() {
    if (!window.twoColumnLayout || HAS_NATIVE_MASONRY) {
        return;
    }
    document.querySelectorAll('#entries-container .glossary-sections:not(.single-section)').forEach(section => {
        const columnWidth = (section.clientWidth - MASONRY_GAP) / 2;
        const columnHeights = [0, 0];
        [...section.children].forEach(item => {
            const column = columnHeights[0] <= columnHeights[1] ? 0 : 1;
            const x = column * (columnWidth + MASONRY_GAP);
            const y = columnHeights[column];
            item.style.width = `${columnWidth}px`;
            item.style.transform = `translate(${x}px, ${y}px)`;
            item.style.visibility = 'visible';
            columnHeights[column] += item.offsetHeight + MASONRY_GAP;
        });
        
        section.style.height = `${Math.max(columnHeights[0], columnHeights[1]) - MASONRY_GAP}px`;
    });
}

function scheduleMasonry() {
    if (!window.twoColumnLayout || HAS_NATIVE_MASONRY || masonryRaf) {
        return;
    }
    masonryRaf = requestAnimationFrame(() => {
        masonryRaf = null;
        layoutMasonry();
        reportButtonRects();
    });
}

function observeMasonry(root) {
    if (!window.twoColumnLayout || HAS_NATIVE_MASONRY || root.classList.contains('single-section')) {
        return;
    }
    masonryObserver ??= new ResizeObserver(scheduleMasonry);
    [...root.children].forEach(item => masonryObserver.observe(item));
    scheduleMasonry();
}

window.addEventListener('resize', () => {
    hideAudioSourceMenu();
    requestAnimationFrame(reportButtonRects);
    scheduleMasonry();
});

document.addEventListener('click', (event) => {
    if (!event.target.closest?.('.audio-source-menu')) {
        hideAudioSourceMenu();
    }
});

document.addEventListener('toggle', () => requestAnimationFrame(reportButtonRects), true);

window.renderPopup = function() {
    resetDictionaryMediaObserver();
    const container = document.getElementById('entries-container');
    if (!window.entryCount) {
        return;
    }
    const renderToken = window.__mangayomiHoshiRenderToken;
    // One lookup token can span several redirects and history restorations.
    const page = { complete: false };
    pageRender = page;
    const isCurrentRender = () => pageRender === page && renderToken === window.__mangayomiHoshiRenderToken;
    
    (async () => {
        for (let idx = 0; idx < window.entryCount; idx++) {
            if (!isCurrentRender()) return;
            window.lookupEntries ??= [];
            if (!window.lookupEntries[idx]) {
                const entries = await webkit.messageHandlers.getEntries.postMessage({
                    start: idx,
                    count: Math.min(4, window.entryCount - idx)
                });
                if (!isCurrentRender()) return;
                entries.forEach((entry, offset) => {
                    window.lookupEntries[idx + offset] = entry;
                });
            }
            const entry = window.lookupEntries[idx];
            if (!entry) {
                continue;
            }
            
            if (idx > 0) {
                container.appendChild(document.createElement('hr'));
            }
            
            if (entry.type === 'mangatan-yomitan-kanji-v1') {
                container.appendChild(createKanjiEntry(entry));
                if (idx > 0) await new Promise(r => requestAnimationFrame(r));
                if (!isCurrentRender()) return;
                continue;
            }

            const entryDiv = el('div', { className: 'entry' });
            entryDiv.appendChild(createEntryHeader(entry, idx));
            
            if (window.audioEnableAutoplay && window.audioSources?.length && idx === 0) {
                setTimeout(() => {
                    if (isCurrentRender()) playEntryAudio(idx);
                }, 70);
            }
            
            const tags = createTags(entry);
            if (tags) {
                entryDiv.appendChild(tags);
            }
            
            container.appendChild(entryDiv);
            
            const glossarySections = el('div', { className: 'glossary-sections' });
            entryDiv.appendChild(glossarySections);
            
            const grouped = Object.create(null);
            entry.glossaries.forEach(g => {
                (grouped[g.dictionary] ??= []).push({
                    content: g.content,
                    definitionTags: g.definitionTags,
                    termTags: g.termTags
                });
            });
            
            const dictNames = Object.keys(grouped);
            const openDictionaries = initialOpenDictionaries(dictNames);
            glossarySections.classList.toggle('single-section', dictNames.length === 1);
            for (let dictIdx = 0; dictIdx < dictNames.length; dictIdx++) {
                if (!isCurrentRender()) return;
                const dictName = dictNames[dictIdx];
                glossarySections.appendChild(createGlossarySection(dictName, grouped[dictName], openDictionaries.has(dictName), idx));
                if (idx === 0) {
                    scheduleMasonry();
                    await new Promise(r => requestAnimationFrame(r));
                    if (!isCurrentRender()) return;
                }
            }
            observeMasonry(glossarySections);
            
            if (idx > 0) {
                await new Promise(r => requestAnimationFrame(r));
                if (!isCurrentRender()) return;
            }
        }

        if (!isCurrentRender()) return;
        
        container.querySelectorAll('.glossary-content ruby').forEach(ruby => {
            ruby.childNodes.forEach(node => {
                if (node.nodeType === Node.TEXT_NODE && node.textContent.trim()) {
                    const span = document.createElement('span');
                    span.textContent = node.textContent;
                    node.replaceWith(span);
                }
            });
        });
        page.complete = true;
    })().catch(() => {
        if (isCurrentRender()) {
            window.hoshiBridge?.messageHandlers?.renderFailed?.postMessage(renderToken);
        }
    });

    if (window.twoColumnLayout && !document.getElementById('popup-two-column-layout')) {
        const layoutStyle = document.createElement('style');
        layoutStyle.id = 'popup-two-column-layout';
        layoutStyle.textContent = `
            .glossary-sections {
                ${HAS_NATIVE_MASONRY
                ? `display: grid-lanes;
                grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
                gap: ${MASONRY_GAP}px;
                align-items: start;`
                : `position: relative;`}
                margin-top: calc(8px * var(--popup-scale));
            }
            .glossary-sections > .glossary-group {
                margin-top: 0;
            }
            ${HAS_NATIVE_MASONRY ? '' : `
            .glossary-sections:not(.single-section) > .glossary-group {
                position: absolute;
                left: 0;
                top: 0;
                visibility: hidden;
            }
            `}
            .glossary-sections.single-section {
                display: block;
            }
        `;
        document.body.appendChild(layoutStyle);
    }
    
    if (window.compactGlossaries && !document.getElementById('popup-compact-glossaries')) {
        const glossaryStyle = document.createElement('style');
        glossaryStyle.id = 'popup-compact-glossaries';
        glossaryStyle.textContent = `
            ul[data-sc-content="glossary"],
            ol[data-sc-content="glossary"],
            .glossary-list {
                list-style: none;
                padding-left: 0;
                margin: 0;
            }
            ul[data-sc-content="glossary"] > li,
            ol[data-sc-content="glossary"] > li,
            .glossary-list > li {
                display: inline;
            }
            ul[data-sc-content="glossary"] > li:not(:last-child)::after,
            ol[data-sc-content="glossary"] > li:not(:last-child)::after,
            .glossary-list > li:not(:last-child)::after {
                content: " | ";
                opacity: 0.6;
            }
        `;
        document.body.appendChild(glossaryStyle);
    }
    
    if (window.compactPitchAccents && !document.getElementById('popup-compact-pitch-accents')) {
        const pitchStyle = document.createElement('style');
        pitchStyle.id = 'popup-compact-pitch-accents';
        pitchStyle.textContent = `
            .pitch-entries, .pitch-entries > li { display: inline; }
            .pitch-entries > li { white-space: nowrap; }
            .pitch-entries > li:not(:last-child)::after { content: " | "; opacity: 0.6; white-space: normal; }
            .pitch-dict-label { margin-right: 4px; }
        `;
        document.body.appendChild(pitchStyle);
    }
    
    if (window.customCSS && !document.getElementById('popup-custom-css')) {
        const customStyle = document.createElement('style');
        customStyle.id = 'popup-custom-css';
        customStyle.textContent = window.customCSS;
        document.body.appendChild(customStyle);
    }
    
    if (container.clickAttached) {
        return;
    }
    container.clickAttached = true;
    container.addEventListener('click', (e) => {
        const target = e.target?.nodeType === Node.TEXT_NODE ? e.target.parentElement : e.target;
        if (hasPopupTextSelection()) {
            return;
        }
        lastSelection = '';
        if (target?.closest('summary')) {
            return;
        }
        if (!target?.closest('.glossary-content') && !target?.closest('.expr-tag')) {
            webkit.messageHandlers.tapOutside.postMessage(null);
            return;
        }
        const selected = window.hoshiSelection?.selectText(e.clientX, e.clientY, window.scanLength);
        if (!selected) {
            webkit.messageHandlers.tapOutside.postMessage(null);
            return;
        }
    });
};

document.addEventListener('selectionchange', rememberPopupTextSelection);

// The embedded WebView owns keyboard focus while the popup is open, so handle
// paging here and bridge dismissal instead of relying on Flutter's focus tree.
document.addEventListener('keydown', (event) => {
    const scrollDirections = {
        ArrowDown: 0.25,
        ArrowUp: -0.25,
        PageDown: 0.8,
        PageUp: -0.8,
        AudioVolumeDown: 0.8,
        AudioVolumeUp: -0.8
    };
    const direction = scrollDirections[event.key];
    const scrollingElement = document.scrollingElement;
    if (direction && scrollingElement) {
        event.preventDefault();
        event.stopPropagation();
        scrollingElement.scrollBy({
            top: Math.max(48, scrollingElement.clientHeight * Math.abs(direction)) * Math.sign(direction),
            behavior: window.eInkMode ? 'auto' : 'smooth'
        });
        return;
    }
    if ((event.key === 'Home' || event.key === 'End') && scrollingElement) {
        event.preventDefault();
        event.stopPropagation();
        scrollingElement.scrollTo({
            top: event.key === 'Home' ? 0 : scrollingElement.scrollHeight,
            behavior: window.eInkMode ? 'auto' : 'smooth'
        });
        return;
    }
    if (event.key !== 'Escape' && event.key !== 'Backspace' && event.key !== 'BrowserBack') {
        return;
    }
    event.preventDefault();
    event.stopPropagation();
    webkit.messageHandlers.dismissPopup.postMessage(null);
}, true);

// The Flutter popup scrolls its own document, without Android's iframe host.
window.hoshiPopupGeometry = {
    scrollByViewport(direction, scale) {
        const root = document.scrollingElement;
        if (!root) return;
        root.scrollBy({top: direction * root.clientHeight * scale, behavior: 'auto'});
    }
};
