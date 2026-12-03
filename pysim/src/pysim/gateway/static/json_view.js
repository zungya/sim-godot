'use strict';
// Preserve Python's JSON number spelling, key order and Unicode without parsing in JavaScript.
const JsonView = (() => {
  function* parts(text) {
    let depth = 0, end = 0;
    for (const match of text.matchAll(/"(?:\\[\s\S]|[^"\\])*"|[{}\[\],:]/g)) {
      yield text.slice(end, match.index);
      const token = match[0], index = match.index;
      if (token === '{' || token === '[') {
        yield token;
        if (text[index + 1] !== (token === '{' ? '}' : ']')) {
          depth++;
          yield '\n' + '  '.repeat(depth);
        }
      } else if (token === '}' || token === ']') {
        if (text[index - 1] !== (token === '}' ? '{' : '[')) {
          depth--;
          yield '\n' + '  '.repeat(depth);
        }
        yield token;
      } else if (token === ',') yield ',\n' + '  '.repeat(depth);
      else yield token === ':' ? ': ' : token;
      end = index + token.length;
    }
    yield text.slice(end);
  }
  function* searchParts(row, project) {
    const view = project ? project(row) : row.view;
    yield view.summary + ' ';
    if (row.view.type === 'unparseable') yield row.view.json;
    else yield* parts(row.view.json);
    yield ' ' + view.origin + ' ' + view.status + ' ' + row.session;
  }
  const matches = new WeakMap();
  return {
    format: text => [...parts(text)].join(''),
    matches(row, query, project = null) {
      const cached = matches.get(row);
      if (cached?.query === query && cached.project === project && cached.language === (project?.language || '')) return cached.result;
      // Search the old, indented representation as a stream. Do not allocate or retain pretty JSON.
      let tail = '', result = false;
      for (const part of searchParts(row, project)) {
        const chunk = tail + part.toLocaleLowerCase();
        if (chunk.includes(query)) { result = true; break; }
        tail = chunk.slice(Math.max(0, chunk.length - query.length + 1));
      }
      matches.set(row, {query, result, project, language: project?.language || ''});
      return result;
    }
  };
})();
