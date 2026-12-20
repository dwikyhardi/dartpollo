import { defaultKeymap, history, historyKeymap } from '@codemirror/commands';
import { HighlightStyle, StreamLanguage, bracketMatching, syntaxHighlighting } from '@codemirror/language';
import { dart } from '@codemirror/legacy-modes/mode/clike';
import { json } from '@codemirror/legacy-modes/mode/javascript';
import { yaml } from '@codemirror/legacy-modes/mode/yaml';
import { lintGutter, setDiagnostics } from '@codemirror/lint';
import { highlightSelectionMatches, search, searchKeymap } from '@codemirror/search';
import { EditorState, type Extension } from '@codemirror/state';
import { EditorView, highlightActiveLine, keymap, lineNumbers } from '@codemirror/view';
import { tags } from '@lezer/highlight';

const graphqlKeywords =
  /^(query|mutation|subscription|fragment|on|type|input|enum|interface|union|scalar|schema|extend|implements|directive|repeatable|true|false|null)$/;

const graphql = StreamLanguage.define<{ block: boolean }>({
  name: 'graphql',
  startState: () => ({ block: false }),
  copyState: (state) => ({ ...state }),
  token(stream, state) {
    if (state.block || stream.match('"""')) {
      state.block = true;
      while (!stream.eol()) {
        if (stream.match('\\"""')) continue;
        if (stream.match('"""')) {
          state.block = false;
          break;
        }
        stream.next();
      }
      return 'string';
    }
    if (stream.eatSpace()) return null;
    if (stream.match(/^"(?:[^"\\]|\\.)*"?/)) return 'string';
    if (stream.eat('#')) {
      stream.skipToEnd();
      return 'comment';
    }
    if (stream.match(/^\$\w+/)) return 'variableName';
    if (stream.match(/^@\w+/)) return 'meta';
    if (stream.match(/^-?\d+(\.\d+)?([eE][+-]?\d+)?/)) return 'number';
    const word = stream.match(/^[A-Za-z_]\w*/) as RegExpMatchArray | null;
    if (word) {
      // A field may be called `type` or `query`.
      if (graphqlKeywords.test(word[0]) && !stream.match(/^\s*:/, false)) return 'keyword';
      return /^[A-Z]/.test(word[0]) ? 'typeName' : 'propertyName';
    }
    stream.next();
    return null;
  },
  languageData: { commentTokens: { line: '#' } },
});

const languages = {
  graphql,
  dart: StreamLanguage.define(dart),
  // The JSON mode names its keys `property`, which is not a tag name by itself.
  json: StreamLanguage.define({ ...json, tokenTable: { property: tags.propertyName } }),
  yaml: StreamLanguage.define(yaml),
};

const colors = HighlightStyle.define([
  { tag: [tags.keyword, tags.atom, tags.bool, tags.null], color: 'var(--orange)' },
  { tag: [tags.string, tags.special(tags.string)], color: 'var(--green)' },
  { tag: tags.number, color: 'var(--blue-strong)' },
  { tag: [tags.typeName, tags.className, tags.definition(tags.typeName)], color: 'var(--blue)' },
  { tag: [tags.propertyName, tags.attributeName, tags.standard(tags.variableName)], color: 'var(--violet)' },
  { tag: tags.meta, color: 'var(--orange)' },
  { tag: tags.comment, color: 'var(--faint)' },
]);

const theme = EditorView.theme(
  {
    '&': { height: '100%', color: 'var(--text)', backgroundColor: 'var(--code)', fontSize: '.82rem' },
    // The gutter would cover a ring drawn here, so playground.css draws it.
    '&.cm-focused': { outline: 'none' },
    '.cm-scroller': { fontFamily: "ui-monospace, 'SFMono-Regular', Menlo, Consolas, monospace", lineHeight: '1.6' },
    '.cm-content': { caretColor: 'var(--text)', padding: '.6rem 0' },
    '.cm-gutters': { backgroundColor: 'var(--code)', color: 'var(--faint)', border: 'none' },
    '.cm-activeLine, .cm-activeLineGutter': { backgroundColor: 'transparent' },
    '&.cm-focused .cm-activeLine': { backgroundColor: '#ffffff0a' },
    '.cm-content ::selection, .cm-line::selection': { backgroundColor: '#375fad' },
    '.cm-selectionMatch': { backgroundColor: '#34363b' },
    '.cm-searchMatch': { backgroundColor: '#6c513c' },
    '.cm-searchMatch-selected': { backgroundColor: '#8a5a2f' },
    '&.cm-focused .cm-matchingBracket': { backgroundColor: '#45484f', outline: 'none' },
    '.cm-panels': { backgroundColor: 'var(--surface)', color: 'var(--text)', borderColor: 'var(--line-soft)' },
    '.cm-panels.cm-panels-top': { borderBottom: '1px solid var(--line-soft)' },
    '.cm-textfield': { minHeight: '32px', backgroundColor: 'var(--canvas)', border: '1px solid var(--line)', borderRadius: '4px', fontSize: '.8rem' },
    '.cm-button': { minHeight: '32px', backgroundImage: 'none', backgroundColor: 'var(--raised)', border: '1px solid var(--line)', borderRadius: '4px', fontSize: '.8rem' },
    '.cm-panel.cm-search label': { fontSize: '.8rem' },
    '.cm-tooltip': { backgroundColor: 'var(--raised)', border: '1px solid var(--line)', borderRadius: '4px', maxWidth: 'min(32rem, 90vw)' },
  },
  { dark: true },
);

/** A place in the text, counted from 1. */
export interface Place {
  line: number;
  column: number;
}

export interface Editor {
  text(): string;
  /** Replaces the text; in an editable editor this also ends the undo history. */
  setText(text: string): void;
  /** Marks one problem, or clears the mark. */
  mark(problem: ({ message: string } & Place) | null): void;
  goTo(place: Place): void;
}

/** Puts a CodeMirror editor in [parent]. Without [onChange] it is read-only. */
export function createEditor(
  parent: HTMLElement,
  label: string,
  language: keyof typeof languages,
  onChange?: () => void,
): Editor {
  const extensions: Extension = [
    lineNumbers(),
    highlightActiveLine(),
    bracketMatching(),
    highlightSelectionMatches(),
    search({ top: true }),
    languages[language],
    syntaxHighlighting(colors),
    theme,
    // Tab is not bound, so it always leaves the editor.
    keymap.of([...defaultKeymap, ...historyKeymap, ...searchKeymap]),
    onChange
      ? [
          history(),
          lintGutter(),
          EditorView.contentAttributes.of({ 'aria-label': label }),
          EditorView.updateListener.of((update) => {
            if (update.docChanged) onChange();
          }),
        ]
      : [
          EditorState.readOnly.of(true),
          EditorView.editable.of(false),
          EditorView.contentAttributes.of({ 'aria-label': label, tabindex: '0' }),
        ],
  ];
  const view = new EditorView({ parent, state: EditorState.create({ extensions }) });

  const offset = ({ line, column }: Place) => {
    const found = view.state.doc.line(Math.min(Math.max(line, 1), view.state.doc.lines));
    return Math.min(found.from + column - 1, found.to);
  };

  return {
    text: () => view.state.doc.toString(),
    setText(text) {
      if (onChange) return view.setState(EditorState.create({ doc: text, extensions }));
      // Replacing only what differs keeps the reader's scroll position.
      const old = view.state.doc.toString();
      const shortest = Math.min(old.length, text.length);
      let start = 0;
      while (start < shortest && old[start] === text[start]) start++;
      let end = 0;
      while (end < shortest - start && old[old.length - 1 - end] === text[text.length - 1 - end]) end++;
      view.dispatch({ changes: { from: start, to: old.length - end, insert: text.slice(start, text.length - end) } });
    },
    mark(problem) {
      if (!problem) return view.dispatch(setDiagnostics(view.state, []));
      const from = offset(problem);
      const word = view.state.wordAt(from);
      view.dispatch(
        setDiagnostics(view.state, [
          { from, to: word && word.to > from ? word.to : from, severity: 'error', message: problem.message },
        ]),
      );
    },
    goTo(place) {
      const anchor = offset(place);
      view.dispatch({ selection: { anchor }, effects: EditorView.scrollIntoView(anchor, { y: 'center' }) });
      view.focus();
    },
  };
}
