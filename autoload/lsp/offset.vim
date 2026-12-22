vim9script

import './util.vim'

# Functions for encoding and decoding the LSP position offsets.  Language
# servers support either UTF-8 or UTF-16 or UTF-32 position offsets.  The
# character related Vim functions use the UTF-32 position offset.  The
# encoding used is negotiated during the language server initialization.

# Encode the UTF-32 character offset in the LSP position "pos" to the encoding
# negotiated with the language server.
#
# Modifies in-place the UTF-32 offset in pos.character to a UTF-8 or UTF-16 or
# UTF-32 offset.
export def EncodePosition(lspserver: dict<any>, bnr: number, pos: dict<number>)
  if has('patch-9.0.1629')
    if lspserver.posEncoding == 32 || bnr <= 0
      # LSP client plugin also uses utf-32 encoding
      return
    endif

    :silent! bnr->bufload()
    var text = bnr->getbufline(pos.line + 1)->get(0, '')
    if text->empty()
      return
    endif

    if lspserver.posEncoding == 16
      pos.character = text->utf16idx(pos.character, true, true)
    else
      pos.character = text->byteidxcomp(pos.character)
    endif
  endif
enddef

# Return the UTF-32 offset for the UTF-8 or UTF-16 offset "character" in the
# line "text".
def DecodeCharacter(text: string, character: number, posEncoding: number): number
  # The offset in an empty line and an out-of-bounds offset are not decoded.
  if character == 0 || text->empty()
    return character
  endif

  var textLen = posEncoding == 16 ? text->strutf16len(true) : text->strlen()
  if character > textLen
    return character
  elseif character == textLen
    return text->strchars()
  endif
  return posEncoding == 16 ? text->charidx(character, true, true)
			   : text->charidx(character, true)
enddef

# Decode the character offset in the LSP position "pos" using the encoding
# negotiated with the language server to a UTF-32 offset.
#
# Modifies in-place the UTF-8 or UTF-16 or UTF-32 offset in pos.character to a
# UTF-32 offset.
export def DecodePosition(lspserver: dict<any>, bnr: number, pos: dict<number>)
  if has('patch-9.0.1629')
    if lspserver.posEncoding == 32 || bnr <= 0
      # LSP client plugin also uses utf-32 encoding
      return
    endif

    :silent! bnr->bufload()
    var text = bnr->getbufline(pos.line + 1)->get(0, '')
    pos.character = DecodeCharacter(text, pos.character, lspserver.posEncoding)
  endif
enddef

# Encode the start and end UTF-32 character offsets in the LSP range "range"
# to the encoding negotiated with the language server.
#
# Modifies in-place the UTF-32 offset in range.start.character and
# range.end.character to a UTF-8 or UTF-16 or UTF-32 offset.
export def EncodeRange(lspserver: dict<any>, bnr: number,
		       range: dict<dict<number>>)
  if has('patch-9.0.1629')
    if lspserver.posEncoding == 32
      return
    endif

    EncodePosition(lspserver, bnr, range.start)
    EncodePosition(lspserver, bnr, range.end)
  endif
enddef

# Decode the start and end character offsets in the LSP range "range" to
# UTF-32 offsets.
#
# Modifies in-place the offset value in range.start.character and
# range.end.character to a UTF-32 offset.
export def DecodeRange(lspserver: dict<any>, bnr: number,
		       range: dict<dict<number>>)
  if has('patch-9.0.1629')
    if lspserver.posEncoding == 32
      return
    endif

    DecodePosition(lspserver, bnr, range.start)
    DecodePosition(lspserver, bnr, range.end)
  endif
enddef

# Decode the start and end character offsets in the "range" of each of the LSP
# items "items" to UTF-32 offsets.
#
# Passing "lspserver" to a function is slow, as Vim checks the type of each of
# its many items.  So for a long list this is much faster than calling
# DecodeRange() for each item.
export def DecodeItemRanges(lspserver: dict<any>, bnr: number,
			    items: list<dict<any>>)
  if has('patch-9.0.1629')
    const posEncoding: number = lspserver.posEncoding
    if posEncoding == 32 || bnr <= 0
      return
    endif

    :silent! bnr->bufload()
    for item in items
      for pos in [item.range.start, item.range.end]
	if pos.character > 0
	  var text = bnr->getbufline(pos.line + 1)->get(0, '')
	  pos.character = DecodeCharacter(text, pos.character, posEncoding)
	endif
      endfor
    endfor
  endif
enddef

# Encode the range in the LSP position "location" to the encoding negotiated
# with the language server.
#
# Modifies in-place the UTF-32 offset in location.range to a UTF-8 or UTF-16
# or UTF-32 offset.
export def EncodeLocation(lspserver: dict<any>, location: dict<any>)
  if has('patch-9.0.1629')
    if lspserver.posEncoding == 32
      return
    endif

    var bnr = 0
    if location->has_key('targetUri')
      # LocationLink
      bnr = util.LspUriToBufnr(location.targetUri)
      if bnr > 0
	# We use only the "targetSelectionRange" item.  The
	# "originSelectionRange" and the "targetRange" items are not used.
	lspserver.encodeRange(bnr, location.targetSelectionRange)
      endif
    else
      # Location
      bnr = util.LspUriToBufnr(location.uri)
      if bnr > 0
	lspserver.encodeRange(bnr, location.range)
      endif
    endif
  endif
enddef

# Decode the range in the LSP location "location" to UTF-32.
#
# Modifies in-place the offset value in location.range to a UTF-32 offset.
export def DecodeLocation(lspserver: dict<any>, location: dict<any>)
  if has('patch-9.0.1629')
    if lspserver.posEncoding == 32
      return
    endif

    var bnr = 0
    if location->has_key('targetUri')
      # LocationLink
      bnr = util.LspUriToBufnr(location.targetUri)
      # We use only the "targetSelectionRange" item.  The
      # "originSelectionRange" and the "targetRange" items are not used.
      lspserver.decodeRange(bnr, location.targetSelectionRange)
    else
      # Location
      bnr = util.LspUriToBufnr(location.uri)
      lspserver.decodeRange(bnr, location.range)
    endif
  endif
enddef

# vim: tabstop=8 shiftwidth=2 softtabstop=2 noexpandtab
