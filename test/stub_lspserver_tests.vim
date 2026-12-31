vim9script
# Unit tests using a stub language server

import '../autoload/lsp/lspserver.vim' as lserver
import '../autoload/lsp/lsp.vim' as lsp
import '../autoload/lsp/codeaction.vim' as codeaction
import '../autoload/lsp/signature.vim' as signature
import '../autoload/lsp/completion.vim' as completion
import '../autoload/lsp/handlers.vim' as handlers
import '../autoload/lsp/diag.vim' as diag
import '../autoload/lsp/util.vim' as util
import '../autoload/lsp/buffer.vim' as buf
import '../autoload/lsp/capabilities.vim'

def CaptureNotification(notifications: list<dict<any>>, method: string,
			params: any = {}): void
  notifications->add({method: method, params: params->deepcopy()})
enddef

def StubDiagHandler(diags: list<dict<any>>): list<dict<any>>
  return diags
enddef

def MakeTestLspServer(notifications: list<dict<any>>): dict<any>
  var lspserver = lserver.NewLspServer({
	name: 'test',
	path: 'test-lsp',
	args: [],
	clientCapabilities: {},
	customNotificationHandlers: {},
	customRequestHandlers: {},
	debug: false,
	features: {},
	forceOffsetEncoding: '',
	initializationOptions: {},
	languageId: '',
	processDiagHandler: StubDiagHandler,
	rootSearch: [],
	runIfSearch: [],
	runUnlessSearch: [],
	syncInit: false,
	traceLevel: 'off',
	workspaceConfig: {}
      })
  lspserver.textDocumentSync = 2
  # Not set by NewLspServer() -- only assigned while processing the
  # "initialize" response -- but the incremental-sync code path needs it.
  lspserver.posEncoding = 32
  lspserver.sendNotification = function(CaptureNotification, [notifications])
  return lspserver
enddef

def MakeCodeActionServer(name: string, actions: list<dict<any>>,
		execCmds: list<string>): dict<any>
  var lspserver = MakeTestLspServer([])
  lspserver.name = name
  lspserver.running = true
  lspserver.ready = true
  lspserver.isCodeActionProvider = true
  lspserver.featureEnabled = (_feature: string): bool => true
  lspserver.codeActionAsync = (_, _, _, query, Cbfunc) => {
    Cbfunc(lspserver, actions->deepcopy(), query, {})
  }
  lspserver.executeCommand = (cmd: dict<any>) => {
    execCmds->add(cmd->get('command', ''))
  }
  return lspserver
enddef

def SeedBufferDiagnostics(diags: list<dict<any>>): void
  g:LspOptionsSet({autoHighlightDiags: false})
  var diagSrv = MakeTestLspServer([])
  diagSrv.features = {diagnostics: true}
  diagSrv.featureEnabled = (_) => true
  diag.DiagNotification(diagSrv, util.LspBufnrToUri(bufnr()), diags, 'push')
enddef

def ClearBufferDiagnostics(): void
  diag.DiagRemoveFile(bufnr())
  g:LspOptionsSet({autoHighlightDiags: true})
enddef

def CaptureResponse(responses: list<dict<any>>, request: dict<any>,
      result: any, error: dict<any>): void
  responses->add({id: request.id, result: result, error: error->deepcopy()})
enddef

def CaptureMessage(messages: list<dict<any>>, msg: dict<any>): void
  messages->add(msg->deepcopy())
enddef

def MakeRequestTestLspServer(responses: list<dict<any>>): dict<any>
  var lspserver = MakeTestLspServer([])
  lspserver.sendResponse = function(CaptureResponse, [responses])
  return lspserver
enddef

def AssertRequestError(lspserver: dict<any>, responses: list<dict<any>>,
          request: dict<any>, code: number)
  responses->filter('0')
  lspserver.processRequest(request)
  assert_equal(1, responses->len())
  assert_equal(request.id, responses[0].id)
  assert_equal(code, responses[0].error.code)
enddef

def g:Test_RequestValidation_InvalidRequest()
  var responses: list<dict<any>> = []
  var lspserver = MakeRequestTestLspServer(responses)

  # -32600 InvalidRequest: object params are required but missing.
  AssertRequestError(lspserver, responses,
    {id: 1, method: 'workspace/applyEdit'}, -32600)
  AssertRequestError(lspserver, responses,
    {id: 2, method: 'workspace/configuration'}, -32600)
  AssertRequestError(lspserver, responses,
    {id: 3, method: 'window/showMessageRequest'}, -32600)

  AssertRequestError(lspserver, responses,
    {id: 4, method: 'client/registerCapability'}, -32600)
  AssertRequestError(lspserver, responses,
    {id: 5, method: 'client/unregisterCapability'}, -32600)
  AssertRequestError(lspserver, responses,
    {id: 6, method: 'window/workDoneProgress/create'}, -32600)
enddef

def g:Test_RequestValidation_InvalidParamsAndMethodNotFound()
  var responses: list<dict<any>> = []
  var lspserver = MakeRequestTestLspServer(responses)

  # -32602 InvalidParams: params type/shape is invalid.
  AssertRequestError(lspserver, responses,
    {id: 10, method: 'workspace/applyEdit', params: []}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 11, method: 'workspace/applyEdit', params: {}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 12, method: 'workspace/configuration', params: {}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 13, method: 'workspace/configuration', params: {items: {}}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 14, method: 'window/showMessageRequest', params: {}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 15, method: 'window/showMessageRequest', params: {message: 99}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 16, method: 'window/showMessageRequest', params: {message: 'Pick', actions: {}}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 17, method: 'window/showMessageRequest', params: {message: 'Pick', actions: [{}]}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 18, method: 'window/showMessageRequest', params: {message: 'Pick', actions: [{title: 1}]}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 19, method: 'workspace/workspaceFolders', params: {foo: 1}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 20, method: 'workspace/diagnostic/refresh', params: {foo: 1}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 21, method: 'client/registerCapability', params: {}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 22, method: 'client/registerCapability', params: {registrations: {}}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 23, method: 'client/unregisterCapability', params: {}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 24, method: 'client/unregisterCapability', params: {unregisterations: {}}}, -32602)
  AssertRequestError(lspserver, responses,
    {id: 25, method: 'window/workDoneProgress/create', params: {}}, -32602)

  # Unknown method should return MethodNotFound.
  AssertRequestError(lspserver, responses,
    {id: 26, method: 'workspace/notARealMethod', params: {}}, -32601)
enddef

def g:Test_ProcessRequest_CustomHandlerException_ReturnsInternalError()
  var responses: list<dict<any>> = []
  var lspserver = MakeRequestTestLspServer(responses)
  lspserver.customRequestHandlers = {
    'custom/fail': (_, _) => {
      throw 'forced failure'
    }
  }

  AssertRequestError(lspserver, responses,
    {id: 27, method: 'custom/fail', params: {}}, -32603)
enddef

def AssertIgnoredUnknownResponse(lspserver: dict<any>, payload: dict<any>, id: string)
  var traceMsgs: list<string> = []
  lspserver.traceLog = (msg) => traceMsgs->add(msg)
  lspserver.processRequest = (_, _) => assert_report('unexpected request dispatch')
  lspserver.processNotif = (_, _) => assert_report('unexpected notification dispatch')

  var beforeMessages = execute('messages')
  lspserver.data = payload
  lspserver.processMessage()

  assert_equal(1, traceMsgs->len())
  assert_match('Ignored response with unknown id from LSP server:', traceMsgs[0])

  var afterMessages = execute('messages')
  assert_equal(-1, afterMessages->stridx($'Unrecognized id in reponse received from LSP server: {id}'))
  assert_equal(beforeMessages, afterMessages)
enddef

def g:Test_ProcessMessages_IgnoreUnknownResponseId_Result()
  var lspserver = MakeTestLspServer([])
  var unknownId = 'X-unknown-response-id-result'
  AssertIgnoredUnknownResponse(lspserver,
    {
      jsonrpc: '2.0',
      id: unknownId,
      result: {}
    }, unknownId)
enddef

def g:Test_ProcessMessages_IgnoreUnknownResponseId_Error()
  var lspserver = MakeTestLspServer([])
  var unknownId = 'X-unknown-response-id-error'
  AssertIgnoredUnknownResponse(lspserver,
    {
      jsonrpc: '2.0',
      id: unknownId,
      error: {
        code: -32601,
        message: 'Method not found'
      }
    }, unknownId)
enddef

def g:Test_ProcessMessages_RejectsMessageMissingJsonRpc()
  var lspserver = MakeTestLspServer([])
  var traceMsgs: list<string> = []
  lspserver.traceLog = (msg) => traceMsgs->add(msg)
  lspserver.processRequest = (_, _) => assert_report('unexpected request dispatch')
  lspserver.processNotif = (_, _) => assert_report('unexpected notification dispatch')

  # Message without jsonrpc field should be dropped
  lspserver.data = {
    id: 1,
    method: 'test/method'
  }
  lspserver.processMessage()

  assert_equal(1, traceMsgs->len())
  assert_match('Dropping message missing jsonrpc field:', traceMsgs[0])
enddef

def g:Test_ProcessMessages_RejectsMessageWithInvalidJsonRpcVersion()
  var lspserver = MakeTestLspServer([])
  var traceMsgs: list<string> = []
  lspserver.traceLog = (msg) => traceMsgs->add(msg)
  lspserver.processRequest = (_, _) => assert_report('unexpected request dispatch')
  lspserver.processNotif = (_, _) => assert_report('unexpected notification dispatch')

  # Message with wrong jsonrpc version should be dropped
  lspserver.data = {
    jsonrpc: '1.0',
    id: 1,
    method: 'test/method'
  }
  lspserver.processMessage()

  assert_equal(1, traceMsgs->len())
  assert_match('Dropping message with invalid jsonrpc version: 1.0', traceMsgs[0])
enddef

def g:Test_ProcessMessages_AcceptsValidJsonRpcVersion()
  var lspserver = MakeTestLspServer([])
  var traceMsgs: list<string> = []
  var requestsProcessed: number = 0
  lspserver.traceLog = (msg) => traceMsgs->add(msg)
  lspserver.processRequest = (_) => {
    requestsProcessed += 1
  }
  lspserver.processNotif = (_, _) => assert_report('unexpected notification dispatch')

  # Message with correct jsonrpc version should be processed
  lspserver.data = {
    jsonrpc: '2.0',
    id: 1,
    method: 'test/method'
  }
  lspserver.processMessage()

  assert_equal(1, requestsProcessed)
  assert_equal(0, traceMsgs->len())
enddef

def g:Test_PullDiagnostics_RetriggersServerCancelledRequest()
  silent! edit XPullDiagnosticsRetrigger.rs
  setline(1, ['fn main() {}'])

  var queued: list<number> = []
  var rpcOpts: list<dict<any>> = []
  def MockDiagnosticRpc(_method: string, _params: any,
                        opts: dict<any> = {}): dict<any>
    rpcOpts->add(opts->deepcopy())
    return {
      error: {
        code: -32802,
        message: 'server cancelled the request',
        data: {
          retriggerRequest: true
        }
      }
    }
  enddef

  var lspserver = MakeTestLspServer([])
  lspserver.running = true
  lspserver.ready = true
  lspserver.isDiagnosticsProvider = true
  lspserver.features = {diagnostics: true}
  lspserver.featureEnabled = (_) => true
  lspserver.queuePullDiagnostics = (bnr: number) => queued->add(bnr)
  lspserver.rpc = MockDiagnosticRpc

  buf.BufLspServerSet(bufnr(), lspserver)
  lspserver.pullDiagnostics(bufnr())

  assert_equal([{handleError: false}], rpcOpts)
  assert_equal([bufnr()], queued)

  buf.BufLspServerRemove(bufnr(), lspserver)
  :%bw!
enddef

def g:Test_DiagNotification_PushAndPull_AreBothRetained()
  g:LspOptionsSet({autoHighlightDiags: false})
  silent! edit XPushPullDiagnosticsRetained.rs
  setline(1, ['fn main() {}'])

  var lspserver = MakeTestLspServer([])
  lspserver.features = {diagnostics: true}
  lspserver.featureEnabled = (_) => true

  var uri = util.LspBufnrToUri(bufnr())
  var pullDiag = {
    range: {
      start: {line: 0, character: 0},
      end: {line: 0, character: 2}
    },
    code: 'E001',
    message: 'pull diagnostic'
  }
  var pushDiag = {
    range: {
      start: {line: 0, character: 5},
      end: {line: 0, character: 7}
    },
    code: 'W001',
    message: 'push diagnostic'
  }

  diag.DiagNotification(lspserver, uri, [pullDiag], 'pull')
  diag.DiagNotification(lspserver, uri, [pushDiag], 'push')

  var allDiags = diag.GetDiagsForBuf(bufnr())
  assert_equal(2, allDiags->len())
  assert_equal('pull diagnostic', allDiags[0].message)
  assert_equal('push diagnostic', allDiags[1].message)

  # Clearing push diagnostics must not clear previously pulled diagnostics.
  diag.DiagNotification(lspserver, uri, [], 'push')
  allDiags = diag.GetDiagsForBuf(bufnr())
  assert_equal(1, allDiags->len())
  assert_equal('pull diagnostic', allDiags[0].message)

  diag.DiagRemoveFile(bufnr())
  g:LspOptionsSet({autoHighlightDiags: true})
  :%bw!
enddef

def g:Test_DiagNotification_DeduplicatesAcrossPushAndPull()
  g:LspOptionsSet({autoHighlightDiags: false})
  silent! edit XPushPullDiagnosticsDedup.rs
  setline(1, ['fn main() {}'])

  var lspserver = MakeTestLspServer([])
  lspserver.features = {diagnostics: true}
  lspserver.featureEnabled = (_) => true

  var uri = util.LspBufnrToUri(bufnr())
  var sharedDiag = {
    range: {
      start: {line: 0, character: 1},
      end: {line: 0, character: 3}
    },
    code: 'DUP',
    message: 'duplicate across channels'
  }
  var pushOnlyDiag = {
    range: {
      start: {line: 0, character: 8},
      end: {line: 0, character: 10}
    },
    code: 'PUSH',
    message: 'push only'
  }

  diag.DiagNotification(lspserver, uri, [sharedDiag], 'pull')
  diag.DiagNotification(lspserver, uri, [sharedDiag, pushOnlyDiag], 'push')

  var allDiags = diag.GetDiagsForBuf(bufnr())
  assert_equal(2, allDiags->len())
  assert_equal('duplicate across channels', allDiags[0].message)
  assert_equal('push only', allDiags[1].message)

  diag.DiagRemoveFile(bufnr())
  g:LspOptionsSet({autoHighlightDiags: true})
  :%bw!
enddef

def g:Test_ProcessNotif_PublishDiagnostics_NotIgnoredForPullCapableServer()
  g:LspOptionsSet({autoHighlightDiags: false})
  silent! edit XPushDiagnosticsForPullServer.rs
  setline(1, ['fn main() {}'])

  var lspserver = MakeTestLspServer([])
  lspserver.isDiagnosticsProvider = true
  lspserver.features = {diagnostics: true}
  lspserver.featureEnabled = (_) => true

  var uri = util.LspBufnrToUri(bufnr())
  var reply = {
    method: 'textDocument/publishDiagnostics',
    params: {
      uri: uri,
      diagnostics: [{
        range: {
          start: {line: 0, character: 0},
          end: {line: 0, character: 2}
        },
        code: 'PUSH',
        message: 'publish diagnostics processed'
      }]
    }
  }

  handlers.ProcessNotif(lspserver, reply)

  var allDiags = diag.GetDiagsForBuf(bufnr())
  assert_equal(1, allDiags->len())
  assert_equal('publish diagnostics processed', allDiags[0].message)

  diag.DiagRemoveFile(bufnr())
  g:LspOptionsSet({autoHighlightDiags: true})
  :%bw!
enddef

def g:Test_ProcessMessages_InvalidRequest_NonStringMethod_WithId()
  var lspserver = MakeTestLspServer([])
  var outMessages: list<dict<any>> = []
  var traceMsgs: list<string> = []
  lspserver.sendMessage = (msg) => CaptureMessage(outMessages, msg)
  lspserver.traceLog = (msg) => traceMsgs->add(msg)
  lspserver.processRequest = (_, _) => assert_report('unexpected request dispatch')
  lspserver.processNotif = (_, _) => assert_report('unexpected notification dispatch')

  lspserver.data = {
    jsonrpc: '2.0',
    id: 99,
    method: 1
  }
  lspserver.processMessage()

  assert_equal(1, outMessages->len())
  assert_equal('2.0', outMessages[0].jsonrpc)
  assert_equal(99, outMessages[0].id)
  assert_equal(-32600, outMessages[0].error.code)
  assert_equal('Invalid request', outMessages[0].error.message)
  assert_match('Dropping malformed message with non-string method:', traceMsgs[0])
enddef

def g:Test_ProcessMessages_InvalidRequest_InvalidIdType_RespondsWithNullId()
  var lspserver = MakeTestLspServer([])
  var outMessages: list<dict<any>> = []
  var traceMsgs: list<string> = []
  lspserver.sendMessage = (msg) => CaptureMessage(outMessages, msg)
  lspserver.traceLog = (msg) => traceMsgs->add(msg)
  lspserver.processRequest = (_, _) => assert_report('unexpected request dispatch')
  lspserver.processNotif = (_, _) => assert_report('unexpected notification dispatch')

  lspserver.data = {
    jsonrpc: '2.0',
    id: {},
    method: 'workspace/configuration'
  }
  lspserver.processMessage()

  assert_equal(1, outMessages->len())
  assert_equal(null, outMessages[0].id)
  assert_equal(-32600, outMessages[0].error.code)
  assert_match('Dropping malformed request with invalid id type:', traceMsgs[0])
enddef

def g:Test_ProcessMessages_InvalidRequest_MissingMethod_WithId()
  var lspserver = MakeTestLspServer([])
  var outMessages: list<dict<any>> = []
  var traceMsgs: list<string> = []
  lspserver.sendMessage = (msg) => CaptureMessage(outMessages, msg)
  lspserver.traceLog = (msg) => traceMsgs->add(msg)
  lspserver.processRequest = (_, _) => assert_report('unexpected request dispatch')
  lspserver.processNotif = (_, _) => assert_report('unexpected notification dispatch')

  lspserver.data = {
    jsonrpc: '2.0',
    id: 'abc'
  }
  lspserver.processMessage()

  assert_equal(1, outMessages->len())
  assert_equal('abc', outMessages[0].id)
  assert_equal(-32600, outMessages[0].error.code)
  assert_match('Dropping malformed message missing method:', traceMsgs[0])
enddef

def g:Test_ProcessMessages_MalformedNotification_NoResponseSent()
  var lspserver = MakeTestLspServer([])
  var outMessages: list<dict<any>> = []
  var traceMsgs: list<string> = []
  lspserver.sendMessage = (msg) => CaptureMessage(outMessages, msg)
  lspserver.traceLog = (msg) => traceMsgs->add(msg)
  lspserver.processRequest = (_, _) => assert_report('unexpected request dispatch')
  lspserver.processNotif = (_, _) => assert_report('unexpected notification dispatch')

  lspserver.data = {
    jsonrpc: '2.0',
    method: {}
  }
  lspserver.processMessage()

  assert_equal(0, outMessages->len())
  assert_match('Dropping malformed message with non-string method:', traceMsgs[0])
enddef

def g:Test_ProcessMessages_MalformedResponse_BothResultAndError_Dropped()
  var lspserver = MakeTestLspServer([])
  var traceMsgs: list<string> = []
  lspserver.traceLog = (msg) => traceMsgs->add(msg)
  lspserver.processRequest = (_, _) => assert_report('unexpected request dispatch')
  lspserver.processNotif = (_, _) => assert_report('unexpected notification dispatch')

  lspserver.data = {
    jsonrpc: '2.0',
    id: 1,
    result: {},
    error: {code: -32603, message: 'Internal error'}
  }
  lspserver.processMessage()

  assert_equal(1, traceMsgs->len())
  assert_match('Dropping malformed response message:', traceMsgs[0])
enddef

def g:Test_LspAttached_AutocmdContextSingleServer()
  silent! edit XLspAttachedSingleServer.txt
  setline(1, ['single'])

  g:attachEvents = 0
  g:attachedFile = ''
  g:attachedBufnr = -1
  g:attachedServers = []
  var expectedFile = expand('%:p')
  var expectedBufnr = bufnr()
  augroup LspAttachedTest
    autocmd!
    autocmd User LspAttached {
      g:attachEvents += 1
      g:attachedFile = get(g:, 'LspAttachedContext', {})->get('file', '')
      g:attachedBufnr = get(g:, 'LspAttachedContext', {})->get('bufnr', -1)
      g:attachedServers = get(g:, 'LspAttachedContext', {})->get('servers', [])->copy()
    }
  augroup END

  var srv = MakeTestLspServer([])
  buf.BufLspServerSet(bufnr(), srv)

  lsp.FireLspAttachedAutocmd(bufnr())

  assert_equal(1, g:attachEvents)
  assert_equal(expectedFile, g:attachedFile)
  assert_equal(expectedBufnr, g:attachedBufnr)
  assert_equal(['test'], g:attachedServers)

  buf.BufLspServerRemove(bufnr(), srv)
  augroup LspAttachedTest
    autocmd!
  augroup END
  unlet g:attachEvents
  unlet g:attachedFile
  unlet g:attachedBufnr
  unlet g:attachedServers
  :bw!
enddef

def g:Test_LspAttached_AutocmdContextMultipleServers()
  silent! edit XLspAttachedMultipleServers.txt
  setline(1, ['multiple'])

  g:attachEvents = 0
  g:attachedFile = ''
  g:attachedBufnr = -1
  g:attachedServers = []
  var expectedFile = expand('%:p')
  var expectedBufnr = bufnr()
  augroup LspAttachedTest
    autocmd!
    autocmd User LspAttached {
      g:attachEvents += 1
      g:attachedFile = get(g:, 'LspAttachedContext', {})->get('file', '')
      g:attachedBufnr = get(g:, 'LspAttachedContext', {})->get('bufnr', -1)
      g:attachedServers = get(g:, 'LspAttachedContext', {})->get('servers', [])->copy()
    }
  augroup END

  var srv1 = MakeTestLspServer([])
  var srv2 = MakeTestLspServer([])
  buf.BufLspServerSet(bufnr(), srv1)
  buf.BufLspServerSet(bufnr(), srv2)

  lsp.FireLspAttachedAutocmd(bufnr())

  assert_equal(1, g:attachEvents)
  assert_equal(expectedFile, g:attachedFile)
  assert_equal(expectedBufnr, g:attachedBufnr)
  assert_equal(['test', 'test'], g:attachedServers)

  buf.BufLspServerRemove(bufnr(), srv1)
  buf.BufLspServerRemove(bufnr(), srv2)
  augroup LspAttachedTest
    autocmd!
  augroup END
  unlet g:attachEvents
  unlet g:attachedFile
  unlet g:attachedBufnr
  unlet g:attachedServers
  :bw!
enddef

def g:Test_LspDetached_AutocmdFiresForSingleServer()
  silent! edit XLspDetachedSingleServer.txt
  setline(1, ['single'])

  g:detachEvents = 0
  g:detachedFile = ''
  g:detachedBufnr = -1
  g:detachedServers = []
  var expectedFile = expand('%:p')
  var expectedBufnr = bufnr()
  augroup LspDetachedTest
    autocmd!
    autocmd User LspDetached {
      g:detachEvents += 1
      g:detachedFile = get(g:, 'LspDetachedContext', {})->get('file', '')
      g:detachedBufnr = get(g:, 'LspDetachedContext', {})->get('bufnr', -1)
      g:detachedServers = get(g:, 'LspDetachedContext', {})->get('servers', [])->copy()
    }
  augroup END

  var srv = MakeTestLspServer([])
  buf.BufLspServerSet(bufnr(), srv)

  lsp.RemoveFile(bufnr())

  assert_equal(1, g:detachEvents)
  assert_equal(expectedFile, g:detachedFile)
  assert_equal(expectedBufnr, g:detachedBufnr)
  assert_equal(['test'], g:detachedServers)

  augroup LspDetachedTest
    autocmd!
  augroup END
  unlet g:detachEvents g:detachedFile g:detachedBufnr g:detachedServers
  :bw!
enddef

def g:Test_LspDetached_AutocmdFiresOncePerBufferWithMultipleServers()
  silent! edit XLspDetachedMultipleServers.txt
  setline(1, ['multiple'])

  g:detachEvents = 0
  g:detachedFile = ''
  g:detachedBufnr = -1
  g:detachedServers = []
  var expectedFile = expand('%:p')
  var expectedBufnr = bufnr()
  augroup LspDetachedTest
    autocmd!
    autocmd User LspDetached {
      g:detachEvents += 1
      g:detachedFile = get(g:, 'LspDetachedContext', {})->get('file', '')
      g:detachedBufnr = get(g:, 'LspDetachedContext', {})->get('bufnr', -1)
      g:detachedServers = get(g:, 'LspDetachedContext', {})->get('servers', [])->copy()
    }
  augroup END

  var srv1 = MakeTestLspServer([])
  var srv2 = MakeTestLspServer([])
  buf.BufLspServerSet(bufnr(), srv1)
  buf.BufLspServerSet(bufnr(), srv2)

  lsp.RemoveFile(bufnr())

  assert_equal(1, g:detachEvents)
  assert_equal(expectedFile, g:detachedFile)
  assert_equal(expectedBufnr, g:detachedBufnr)
  assert_equal(['test', 'test'], g:detachedServers)

  augroup LspDetachedTest
    autocmd!
  augroup END
  unlet g:detachEvents g:detachedFile g:detachedBufnr g:detachedServers
  :bw!
enddef

def g:Test_LspDetached_AutocmdNotFiredWithoutAttachedServer()
  silent! edit XLspDetachedNoServer.txt
  setline(1, ['none'])

  g:detachEvents = 0
  augroup LspDetachedTest
    autocmd!
    autocmd User LspDetached g:detachEvents += 1
  augroup END

  lsp.RemoveFile(bufnr())

  assert_equal(0, g:detachEvents)

  augroup LspDetachedTest
    autocmd!
  augroup END
  unlet g:detachEvents
  :bw!
enddef

def g:Test_ProcessApplyEditReq_SuccesssfulEdit()
  var lspserver = MakeTestLspServer([])
  var responses: list<dict<any>> = []
  lspserver.sendResponse = (request, result, error) => CaptureResponse(responses, request, result, error)

  lspserver.data = {
    jsonrpc: '2.0',
    id: 1,
    method: 'workspace/applyEdit',
    params: {
      edit: {}
    }
  }
  lspserver.processMessage()

  assert_equal(1, responses->len())
  assert_equal({applied: true}, responses[0].result)
  assert_equal(1, responses[0].error->empty())
enddef

def g:Test_ProcessApplyEditReq_MissingEdit()
  var lspserver = MakeTestLspServer([])
  var responses: list<dict<any>> = []
  lspserver.sendResponse = (request, result, error) => CaptureResponse(responses, request, result, error)

  var request = {
    jsonrpc: '2.0',
    id: 1,
    method: 'workspace/applyEdit',
    params: {}
  }

  AssertRequestError(lspserver, responses, request, -32602)
enddef

def g:Test_ProcessShowMessageRequest_EmptyActions()
  var lspserver = MakeTestLspServer([])
  var responses: list<dict<any>> = []
  lspserver.sendResponse = (request, result, error) => CaptureResponse(responses, request, result, error)

  var request = {
    jsonrpc: '2.0',
    id: 1,
    method: 'window/showMessageRequest',
    params: {
      message: 'Test message',
      actions: []
    }
  }

  AssertRequestError(lspserver, responses, request, -32602)
enddef

def g:Test_ProcessShowMessageRequest_ValidMessage()
  var lspserver = MakeTestLspServer([])
  var responses: list<dict<any>> = []
  lspserver.sendResponse = (request, result, error) => CaptureResponse(responses, request, result, error)

  lspserver.data = {
    jsonrpc: '2.0',
    id: 1,
    method: 'window/showMessageRequest',
    params: {
      message: 'Test message'
    }
  }
  lspserver.processMessage()

  assert_equal(1, responses->len())
  assert_equal(null, responses[0].result)
  assert_equal(1, responses[0].error->empty())
enddef

def g:Test_CodeActionMenu_ServerLabelOnlyForDuplicateTitles()
  g:LspOptionsSet({usePopupInCodeAction: true})

  var actions = [
    {
      title: 'Duplicate action',
      __lsp_server_id: 1,
      __lsp_server_name: 'srvA',
    },
    {
      title: 'Duplicate action',
      __lsp_server_id: 2,
      __lsp_server_name: 'srvB',
    },
    {
      title: 'Unique action',
      __lsp_server_id: 1,
      __lsp_server_name: 'srvA',
    }
  ]

  codeaction.ApplyCodeAction({}, actions, '')

  g:LspOptionsSet({codeActionPopupDetails: 'short'})

  var popups = popup_list()
  assert_equal(1, popups->len())
  var bnr = winbufnr(popups[0])
  assert_equal([
    ' 1. Duplicate action    [srvA] ',
    ' 2. Duplicate action    [srvB] ',
    ' 3. Unique action       [srvA] '
  ], getbufline(bnr, 1, '$'))

  popup_close(popups[0])
  g:LspOptionsSet({usePopupInCodeAction: false})
enddef

def g:Test_ApplyCodeAction_RoutesToOriginServer()
  silent! edit XCodeActionRouting.txt
  setline(1, ['test'])

  var execCmds1: list<string> = []
  var execCmds2: list<string> = []
  var srv1 = MakeTestLspServer([])
  var srv2 = MakeTestLspServer([])

  srv1.name = 'srv1'
  srv1.running = true
  srv1.ready = true
  srv1.executeCommand = (cmd: dict<any>) => {
    execCmds1->add(cmd->get('command', ''))
  }

  srv2.name = 'srv2'
  srv2.running = true
  srv2.ready = true
  srv2.executeCommand = (cmd: dict<any>) => {
    execCmds2->add(cmd->get('command', ''))
  }

  buf.BufLspServerSet(bufnr(), srv1)
  buf.BufLspServerSet(bufnr(), srv2)

  var actions = [
    {
      title: 'Same title',
      command: 'from-server-1',
      __lsp_server_id: srv1.id,
      __lsp_server_name: srv1.name,
    },
    {
      title: 'Same title',
      command: 'from-server-2',
      __lsp_server_id: srv2.id,
      __lsp_server_name: srv2.name,
    }
  ]

  codeaction.ApplyCodeAction({}, actions, '2')

  assert_equal([], execCmds1)
  assert_equal(['from-server-2'], execCmds2)

  buf.BufLspServerRemove(bufnr(), srv1)
  buf.BufLspServerRemove(bufnr(), srv2)
  :bw!
enddef

def g:Test_ApplyCodeAction_RoutesToOriginServer_AfterBufferSwitch()
  silent! edit XCodeActionRoutingOrigin.txt
  setline(1, ['origin'])
  var originBnr = bufnr()

  var execCmds1: list<string> = []
  var execCmds2: list<string> = []
  var srv1 = MakeTestLspServer([])
  var srv2 = MakeTestLspServer([])

  srv1.name = 'srv1'
  srv1.running = true
  srv1.ready = true
  srv1.executeCommand = (cmd: dict<any>) => {
    execCmds1->add(cmd->get('command', ''))
  }

  srv2.name = 'srv2'
  srv2.running = true
  srv2.ready = true
  srv2.executeCommand = (cmd: dict<any>) => {
    execCmds2->add(cmd->get('command', ''))
  }

  buf.BufLspServerSet(originBnr, srv1)
  buf.BufLspServerSet(originBnr, srv2)

  var actions = [
    {
      title: 'Same title',
      command: 'from-server-1',
      __lsp_server_id: srv1.id,
      __lsp_server_name: srv1.name,
      __lsp_bufnr: originBnr,
    },
    {
      title: 'Same title',
      command: 'from-server-2',
      __lsp_server_id: srv2.id,
      __lsp_server_name: srv2.name,
      __lsp_bufnr: originBnr,
    }
  ]

  silent! edit! XCodeActionRoutingOther.txt
  setline(1, ['other'])
  assert_notequal(originBnr, bufnr())

  codeaction.ApplyCodeAction({}, actions, '2')

  assert_equal([], execCmds1)
  assert_equal(['from-server-2'], execCmds2)

  buf.BufLspServerRemove(originBnr, srv1)
  buf.BufLspServerRemove(originBnr, srv2)
  :%bw!
enddef

def g:Test_LspAutoFix_AppliesSinglePreferredAction()
  silent! edit XLspAutoFixPreferred.txt
  set filetype=text
  setline(1, ['line'])
  cursor(1, 1)

  SeedBufferDiagnostics([
    {
      range: {
        start: {line: 0, character: 0},
        end: {line: 0, character: 1}
      },
      message: 'diag'
    }
  ])

  var execCmds: list<string> = []
  var actions = [
    {
      title: 'Apply preferred fix',
      isPreferred: true,
      command: 'preferred.fix',
    },
    {
      title: 'Apply fallback fix',
      command: 'fallback.fix',
    }
  ]
  var srv = MakeCodeActionServer('srv1', actions, execCmds)
  buf.BufLspServerSet(bufnr(), srv)

  lsp.AutoFix()

  assert_equal(['preferred.fix'], execCmds)
  assert_equal([], popup_list())

  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_PrefersPreferredActionForDiagnostic()
  silent! edit XLspAutoFixPreferredSelection.txt
  set filetype=text
  setline(1, ['line'])
  cursor(1, 1)

  SeedBufferDiagnostics([
    {
      range: {
        start: {line: 0, character: 0},
        end: {line: 0, character: 1}
      },
      message: 'diag'
    }
  ])

  var execCmds: list<string> = []
  var actions = [
    {
      title: 'Preferred one',
      isPreferred: true,
      command: 'preferred.one',
    },
    {
      title: 'Fallback',
      command: 'fallback',
    }
  ]
  var srv = MakeCodeActionServer('srv1', actions, execCmds)
  buf.BufLspServerSet(bufnr(), srv)

  lsp.AutoFix()

  assert_equal(['preferred.one'], execCmds)
  assert_equal([], popup_list())

  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_NoPreferredMultipleActionsSkipsDiagnostic()
  silent! edit XLspAutoFixNoPreferredMulti.txt
  set filetype=text
  setline(1, ['line'])
  cursor(1, 1)

  SeedBufferDiagnostics([
    {
      range: {
        start: {line: 0, character: 0},
        end: {line: 0, character: 1}
      },
      message: 'diag'
    }
  ])

  var execCmds: list<string> = []
  var actions = [
    {
      title: 'Fix A',
      command: 'fix.a',
    },
    {
      title: 'Fix B',
      command: 'fix.b',
    }
  ]
  var srv = MakeCodeActionServer('srv1', actions, execCmds)
  buf.BufLspServerSet(bufnr(), srv)

  lsp.AutoFix()

  assert_equal([], execCmds)
  assert_equal([], popup_list())

  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_NoDiagnosticsShowsMessage()
  silent! edit XLspAutoFixNoDiagnostics.txt
  set filetype=text
  setline(1, ['line'])
  cursor(1, 1)

  var execCmds: list<string> = []
  var srv = MakeCodeActionServer('srv1', [], execCmds)
  buf.BufLspServerSet(bufnr(), srv)

  var beforeMessages = execute('messages')
  lsp.AutoFix()
  var afterMessages = execute('messages')

  assert_true(afterMessages->len() >= beforeMessages->len())
  assert_true(afterMessages->stridx('No diagnostics found in the selected range') >= 0)
  assert_equal([], execCmds)

  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_Range_MultipleDiagnostics()
  silent! edit XLspAutoFixRange.txt
  set filetype=text
  setline(1, [
    'a',
    'b',
    'c',
    'd',
    'e',
  ])
  # Simulate diagnostics on lines 2, 3, 4 (descending order)
  var diags = [
    {'range': {'start': {'line': 1, 'character': 0}, 'end': {'line': 1, 'character': 1}}, 'message': 'diag2'},
    {'range': {'start': {'line': 2, 'character': 0}, 'end': {'line': 2, 'character': 1}}, 'message': 'diag3'},
    {'range': {'start': {'line': 3, 'character': 0}, 'end': {'line': 3, 'character': 1}}, 'message': 'diag4'},
  ]
  SeedBufferDiagnostics(diags)

  # Each line's code action returns a preferred action for that diagnostic.
  var execCmds: list<string> = []
  var srv = MakeCodeActionServer('srv1', [], execCmds)
  srv.codeActionAsync = (_fname, line1, _line2, _query, Cbfunc) => {
    var idx = line1 - 1
    if idx >= 1 && idx <= 3
      var diagnum = idx + 1
      var acts = [{
        title: 'Fix diag' .. diagnum,
        isPreferred: true,
        command: 'fix.diag' .. diagnum,
        diagnostics: [{
          range: {
            start: {line: line1 - 1, character: 0},
            end: {line: line1 - 1, character: 1}}}]}]
      Cbfunc(srv, acts, '', {})
    else
      Cbfunc(srv, [], '', {})
    endif
  }
  buf.BufLspServerSet(bufnr(), srv)
  # Range: lines 2-4 (inclusive)
  lsp.AutoFix(2, 4)
  # Should apply fixes for diag4, diag3, diag2 (descending)
  assert_equal(['fix.diag4', 'fix.diag3', 'fix.diag2'], execCmds)

  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_Range_SkipNoPreferred()
  silent! edit XLspAutoFixSkipNoPreferred.txt
  set filetype=text
  setline(1, ['a', 'b'])
  var diags = [
    {'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}, 'message': 'diag1'},
    {'range': {'start': {'line': 1, 'character': 0}, 'end': {'line': 1, 'character': 1}}, 'message': 'diag2'},
  ]
  SeedBufferDiagnostics(diags)

  var execCmds: list<string> = []
  var srv = MakeCodeActionServer('srv1', [], execCmds)
  srv.codeActionAsync = (_fname, line1, _line2, _query, Cbfunc) => {
    if line1 == 1
      # No preferred for diag1
      Cbfunc(srv, [{'title': 'Not preferred', 'command': 'notpreferred'}], '', {})
    else
      # Preferred for diag2
      Cbfunc(srv, [{'title': 'Preferred', 'isPreferred': true, 'command': 'preferred', 'diagnostics': [{'range': {'start': {'line': 1, 'character': 0}, 'end': {'line': 1, 'character': 1}}}]}], '', {})
    endif
  }
  buf.BufLspServerSet(bufnr(), srv)
  lsp.AutoFix(1, 2)
  # line 2 preferred fix is applied first, then the single non-preferred fix.
  assert_equal(['preferred', 'notpreferred'], execCmds)

  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_Range_MultiplePreferred_ShowsMenu()
  silent! edit XLspAutoFixRangePreferredMenu.txt
  set filetype=text
  setline(1, ['a'])
  g:LspOptionsSet({usePopupInCodeAction: true})

  var diags = [
    {'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}, 'message': 'diag1'},
  ]
  SeedBufferDiagnostics(diags)

  var execCmds: list<string> = []
  var srv = MakeCodeActionServer('srv1', [], execCmds)
  srv.codeActionAsync = (_fname, line1, _line2, _query, Cbfunc) => {
    Cbfunc(srv, [
      {
        title: 'Preferred one',
        isPreferred: true,
        command: 'preferred.one',
        diagnostics: [{
          range: {
            start: {line: line1 - 1, character: 0},
            end: {line: line1 - 1, character: 1}}}]},
      {
        title: 'Preferred two',
        isPreferred: true,
        command: 'preferred.two',
        diagnostics: [{
          range: {
            start: {line: line1 - 1, character: 0},
            end: {line: line1 - 1, character: 1}}}]}
    ], '', {})
  }
  buf.BufLspServerSet(bufnr(), srv)

  lsp.AutoFix(1, 1)

  var popups = popup_list()
  assert_equal(1, popups->len())
  var bnr = winbufnr(popups[0])
  var lines = getbufline(bnr, 1, '$')
  assert_equal(2, lines->len())
  assert_match('Preferred one', lines[0])
  assert_match('Preferred two', lines[1])
  assert_equal([], execCmds)

  popup_close(popups[0])
  g:LspOptionsSet({usePopupInCodeAction: false})
  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_Range_PopupDefersNextDiagnostic()
  silent! edit XLspAutoFixPopupDefersNextDiag.txt
  set filetype=text
  setline(1, ['a', 'b'])
  g:LspOptionsSet({usePopupInCodeAction: true})

  var diags = [
    {'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}, 'message': 'diag1'},
    {'range': {'start': {'line': 1, 'character': 0}, 'end': {'line': 1, 'character': 1}}, 'message': 'diag2'},
  ]
  SeedBufferDiagnostics(diags)

  var execCmds: list<string> = []
  var srv = MakeCodeActionServer('srv1', [], execCmds)
  srv.codeActionAsync = (_fname, line1, _line2, _query, Cbfunc) => {
    if line1 == 1
      Cbfunc(srv, [
        {
          title: 'Preferred one',
          isPreferred: true,
          command: 'preferred.one',
          diagnostics: [{
            range: {
              start: {line: 0, character: 0},
              end: {line: 0, character: 1}}}]},
        {
          title: 'Preferred two',
          isPreferred: true,
          command: 'preferred.two',
          diagnostics: [{
            range: {
              start: {line: 0, character: 0},
              end: {line: 0, character: 1}}}]}
      ], '', {})
    else
      Cbfunc(srv, [{
        title: 'Second diag preferred',
        isPreferred: true,
        command: 'second.diag',
        diagnostics: [{
          range: {
            start: {line: 1, character: 0},
            end: {line: 1, character: 1}}}]}], '', {})
    endif
  }
  buf.BufLspServerSet(bufnr(), srv)

  lsp.AutoFix(1, 2)
  # AutoFix processes diagnostics bottom-to-top, so line 2 is applied before
  # the line 1 popup selection is shown.
  assert_equal(['second.diag'], execCmds)

  var popups = popup_list()
  assert_equal(1, popups->len())
  popup_close(popups[0], 1)

  assert_equal(['second.diag', 'preferred.one'], execCmds)

  g:LspOptionsSet({usePopupInCodeAction: false})
  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_Range_PopupCtrlCStopsNextDiagnostic()
  silent! edit XLspAutoFixPopupCtrlCStops.txt
  set filetype=text
  setline(1, ['a', 'b'])
  g:LspOptionsSet({usePopupInCodeAction: true})

  var diags = [
    {'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}, 'message': 'diag1'},
    {'range': {'start': {'line': 1, 'character': 0}, 'end': {'line': 1, 'character': 1}}, 'message': 'diag2'},
  ]
  SeedBufferDiagnostics(diags)

  var execCmds: list<string> = []
  var srv = MakeCodeActionServer('srv1', [], execCmds)
  srv.codeActionAsync = (_fname, line1, _line2, _query, Cbfunc) => {
    if line1 == 1
      Cbfunc(srv, [
        {
          title: 'Preferred one',
          isPreferred: true,
          command: 'preferred.one',
          diagnostics: [{
            range: {
              start: {line: 0, character: 0},
              end: {line: 0, character: 1}}}]},
        {
          title: 'Preferred two',
          isPreferred: true,
          command: 'preferred.two',
          diagnostics: [{
            range: {
              start: {line: 0, character: 0},
              end: {line: 0, character: 1}}}]}
      ], '', {})
    else
      Cbfunc(srv, [{
        title: 'Second diag preferred',
        isPreferred: true,
        command: 'second.diag',
        diagnostics: [{
          range: {
            start: {line: 1, character: 0},
            end: {line: 1, character: 1}}}]}], '', {})
    endif
  }
  buf.BufLspServerSet(bufnr(), srv)

  lsp.AutoFix(1, 2)
  assert_equal(['second.diag'], execCmds)

  var popups = popup_list()
  assert_equal(1, popups->len())
  # Simulate Ctrl-C hard cancel sentinel used by popup filter.
  popup_close(popups[0], -9)

  assert_equal(['second.diag'], execCmds)

  g:LspOptionsSet({usePopupInCodeAction: false})
  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_Range_PopupEscapeContinuesNextDiagnostic()
  silent! edit XLspAutoFixPopupEscapeContinues.txt
  set filetype=text
  setline(1, ['a', 'b'])
  g:LspOptionsSet({usePopupInCodeAction: true})

  var diags = [
    {'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}, 'message': 'diag1'},
    {'range': {'start': {'line': 1, 'character': 0}, 'end': {'line': 1, 'character': 1}}, 'message': 'diag2'},
  ]
  SeedBufferDiagnostics(diags)

  var execCmds: list<string> = []
  var srv = MakeCodeActionServer('srv1', [], execCmds)
  srv.codeActionAsync = (_fname, line1, _line2, _query, Cbfunc) => {
    if line1 == 1
      Cbfunc(srv, [
        {
          title: 'Preferred one',
          isPreferred: true,
          command: 'preferred.one',
          diagnostics: [{
            range: {
              start: {line: 0, character: 0},
              end: {line: 0, character: 1}}}]},
        {
          title: 'Preferred two',
          isPreferred: true,
          command: 'preferred.two',
          diagnostics: [{
            range: {
              start: {line: 0, character: 0},
              end: {line: 0, character: 1}}}]}
      ], '', {})
    else
      Cbfunc(srv, [{
        title: 'Second diag preferred',
        isPreferred: true,
        command: 'second.diag',
        diagnostics: [{
          range: {
            start: {line: 1, character: 0},
            end: {line: 1, character: 1}}}]}], '', {})
    endif
  }
  buf.BufLspServerSet(bufnr(), srv)

  lsp.AutoFix(1, 2)
  assert_equal(['second.diag'], execCmds)

  var popups = popup_list()
  assert_equal(1, popups->len())
  # Simulate Esc soft cancel result used by popup filter.
  popup_close(popups[0], -1)

  assert_equal(['second.diag'], execCmds)

  g:LspOptionsSet({usePopupInCodeAction: false})
  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_Range_ContinuesOnRpcError()
  silent! edit XLspAutoFixContinueOnRpcError.txt
  set filetype=text
  setline(1, ['a', 'b', 'c'])
  var diags = [
    {'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}, 'message': 'diag1'},
    {'range': {'start': {'line': 1, 'character': 0}, 'end': {'line': 1, 'character': 1}}, 'message': 'diag2'},
    {'range': {'start': {'line': 2, 'character': 0}, 'end': {'line': 2, 'character': 1}}, 'message': 'diag3'},
  ]
  SeedBufferDiagnostics(diags)

  var execCmds: list<string> = []
  var srv = MakeCodeActionServer('srv1', [], execCmds)
  srv.codeActionAsync = (_fname, line1, _line2, _query, Cbfunc) => {
    if line1 == 3
      Cbfunc(srv, [], '', {code: -32603, message: 'simulated rpc error'})
    else
      Cbfunc(srv, [{'title': 'Preferred', 'isPreferred': true, 'command': 'ok.' .. line1, 'diagnostics': [{'range': {'start': {'line': line1 - 1, 'character': 0}, 'end': {'line': line1 - 1, 'character': 1}}}]}], '', {})
    endif
  }
  buf.BufLspServerSet(bufnr(), srv)
  lsp.AutoFix(1, 3)
  assert_equal(['ok.2', 'ok.1'], execCmds)

  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srv)
  :bw!
enddef

def g:Test_LspAutoFix_Range_MultiServer_WaitsForAllReplies()
  silent! edit XLspAutoFixRangeMultiServer.txt
  set filetype=text
  setline(1, ['a', 'b'])
  var diags = [
    {'range': {'start': {'line': 0, 'character': 0}, 'end': {'line': 0, 'character': 1}}, 'message': 'diag1'},
    {'range': {'start': {'line': 1, 'character': 0}, 'end': {'line': 1, 'character': 1}}, 'message': 'diag2'},
  ]
  SeedBufferDiagnostics(diags)

  var execErr: list<string> = []
  var execOk: list<string> = []
  var srvErr = MakeCodeActionServer('srvErr', [], execErr)
  var srvOk = MakeCodeActionServer('srvOk', [], execOk)

  srvErr.codeActionAsync = (_fname, _line1, _line2, _query, Cbfunc) => {
    Cbfunc(srvErr, [], '', {code: -32603, message: 'simulated rpc error'})
  }
  srvOk.codeActionAsync = (_fname, line1, _line2, _query, Cbfunc) => {
    Cbfunc(srvOk, [{
      title: 'Preferred',
      isPreferred: true,
      command: 'ok.' .. line1,
      diagnostics: [{
        range: {
          start: {line: line1 - 1, character: 0},
          end: {line: line1 - 1, character: 1}}}]}], '', {})
  }

  buf.BufLspServerSet(bufnr(), srvErr)
  buf.BufLspServerSet(bufnr(), srvOk)

  lsp.AutoFix(1, 2)

  assert_equal([], execErr)
  assert_equal(['ok.2', 'ok.1'], execOk)

  ClearBufferDiagnostics()
  buf.BufLspServerRemove(bufnr(), srvErr)
  buf.BufLspServerRemove(bufnr(), srvOk)
  :bw!
enddef

def g:Test_TextdocDidChange_IncrementalSync_MultiHunkDeleteAppliesBottomUp()
  # Regression test for #836: ":%d" produces two diff hunks; emitting them
  # top-down sends the second hunk's range against a document already
  # shrunk by the first, desyncing the server.
  if !exists('*diff')
    # incrementalSync needs diff(); options.OptionsSet() forces it back off
    # without it, same as the plugin itself falling back to full sync.
    return
  endif
  g:LspOptionsSet({incrementalSync: true})
  silent! edit XIncrementalMultiHunkDelete.c
  var oldLines = ['#include <stdio.h>', '', 'int main() {',
	'    printf("hello world\n");', '    return 0;', '}']
  setline(1, oldLines)

  var notifications: list<dict<any>> = []
  var lspserver = MakeTestLspServer(notifications)
  var bnr = bufnr()
  lspserver.cachedBufferContent[bnr] = oldLines
  lspserver.cachedBufferEol[bnr] = true

  :%d
  lspserver.textdocDidChange(bnr)

  assert_equal(1, notifications->len())
  assert_equal('textDocument/didChange', notifications[0].method)
  var changes = notifications[0].params.contentChanges
  assert_equal(2, changes->len())
  assert_equal({line: 2, character: 0}, changes[0].range.start)
  assert_equal({line: 6, character: 0}, changes[0].range.end)
  assert_equal('', changes[0].text)
  assert_equal({line: 0, character: 0}, changes[1].range.start)
  assert_equal({line: 1, character: 0}, changes[1].range.end)
  assert_equal('', changes[1].text)

  g:LspOptionsSet({incrementalSync: false})
  :%bw!
enddef

def g:Test_TextdocDidChange_IncrementalSync_MultiHunkInsertDescendingOrder()
  if !exists('*diff')
    return
  endif
  g:LspOptionsSet({incrementalSync: true})
  silent! edit XIncrementalMultiHunkInsert.txt
  var oldLines = ['one', 'two', 'three']
  setline(1, oldLines)

  var notifications: list<dict<any>> = []
  var lspserver = MakeTestLspServer(notifications)
  var bnr = bufnr()
  lspserver.cachedBufferContent[bnr] = oldLines
  lspserver.cachedBufferEol[bnr] = true

  setline(1, ['zero', 'one', 'two', 'inserted', 'three'])
  lspserver.textdocDidChange(bnr)

  var changes = notifications[0].params.contentChanges
  assert_equal(2, changes->len())
  assert_equal({line: 2, character: 0}, changes[0].range.start)
  assert_equal({line: 2, character: 0}, changes[0].range.end)
  assert_equal("inserted\n", changes[0].text)
  assert_equal({line: 0, character: 0}, changes[1].range.start)
  assert_equal({line: 0, character: 0}, changes[1].range.end)
  assert_equal("zero\n", changes[1].text)

  g:LspOptionsSet({incrementalSync: false})
  :%bw!
enddef

def g:Test_TextdocDidChange_IncrementalSync_NoEolAnchorsToLastLineEnd()
  # Regression test: without a trailing newline, a hunk reaching the end of
  # the document must anchor to the end of the last line, not to a
  # {line: lineCount, character: 0} position that doesn't exist.
  if !exists('*diff')
    return
  endif
  g:LspOptionsSet({incrementalSync: true})
  silent! edit XIncrementalNoEol.txt
  var oldLines = ['abc', 'def', 'ghi']
  setline(1, oldLines)
  setlocal noeol

  var notifications: list<dict<any>> = []
  var lspserver = MakeTestLspServer(notifications)
  var bnr = bufnr()
  lspserver.cachedBufferContent[bnr] = oldLines
  lspserver.cachedBufferEol[bnr] = false

  :$d
  lspserver.textdocDidChange(bnr)

  var changes = notifications[0].params.contentChanges
  assert_equal(1, changes->len())
  assert_equal({line: 1, character: 3}, changes[0].range.start)
  assert_equal({line: 2, character: 3}, changes[0].range.end)
  assert_equal('', changes[0].text)

  g:LspOptionsSet({incrementalSync: false})
  :%bw!
enddef

# Test for the clientCapabilities language server setting
def g:Test_InitServer_ClientCapabilities()
  var lspserver = MakeTestLspServer([])
  lspserver.clientCapabilities = {
    experimental: {serverStatusNotification: true},
    textDocument: {hover: {contentFormat: ['plaintext']}},
    workspace: {applyEdit: false}
  }
  var initRequests: list<dict<any>> = []
  lspserver.rpc_a = (method, params, Cbfunc) => {
    initRequests->add({method: method, params: params})
  }
  lspserver.initServer(bufnr())

  assert_equal(1, initRequests->len())
  assert_equal('initialize', initRequests[0].method)
  var caps = initRequests[0].params.capabilities
  var defaultCaps = capabilities.GetClientCaps()
  # New capabilities are added
  assert_equal({serverStatusNotification: true}, caps.experimental)
  # Dict values are merged with the default capabilities
  assert_equal(['plaintext'], caps.textDocument.hover.contentFormat)
  assert_equal(defaultCaps.textDocument.hover->keys()->sort(),
	       caps.textDocument.hover->keys()->sort())
  assert_equal(defaultCaps.textDocument.completion,
	       caps.textDocument.completion)
  # Other values replace the default capabilities
  assert_equal(false, caps.workspace.applyEdit)
  assert_equal(defaultCaps.workspace.workspaceFolders,
	       caps.workspace.workspaceFolders)
  # The default client capabilities are not changed
  assert_notequal(['plaintext'], defaultCaps.textDocument.hover.contentFormat)
enddef

# Test for the didOpenParams language server setting
def g:Test_DidOpenParams()
  silent! edit XdidOpenParams.c
  setline(1, 'abc')
  var bnr = bufnr()
  var document = {uri: util.LspBufnrToUri(bnr), languageId: 'c',
		  version: bnr->getbufvar('changedtick'), text: "abc\n"}
  var notifications: list<dict<any>> = []

  # By default only the required parameter is sent
  var lspserver = MakeTestLspServer(notifications)
  lspserver.supportsDidOpenClose = true
  lspserver.textdocDidOpen(bnr, 'c')
  assert_equal([{method: 'textDocument/didOpen',
		 params: {textDocument: document}}], notifications)

  # Other parameters are added, but can't replace the document
  var params = lspserver.serverParams->deepcopy()
  params.didOpenParams = {buildMode: 'never', nested: {a: [1]},
			  textDocument: {uri: 'file:///other'}}
  var servers = [lserver.NewLspServer(params),
		 lserver.NewRootLspServer(params, '/')]
  # The setting is copied
  params.didOpenParams.nested.a[0] = 2
  for server in servers
    server.supportsDidOpenClose = true
    server.sendNotification = function(CaptureNotification, [notifications])
    # Sent each time a file is opened
    for _ in range(2)
      notifications->filter('0')
      server.textdocDidOpen(bnr, 'c')
      assert_equal([{method: 'textDocument/didOpen',
		     params: {buildMode: 'never', nested: {a: [1]},
			      textDocument: document}}], notifications)
    endfor
  endfor

  :%bw!
enddef

# Test for validating the didOpenParams language server setting
def g:Test_AddServer_DidOpenParams()
  var servers: list<dict<any>> = [
    {name: 'didOpenDict', didOpenParams: {buildMode: 'never'}},
    {name: 'didOpenList', didOpenParams: ['never']},
    {name: 'didOpenDefault'}
  ]
  for server in servers
    server->extend({filetype: 'XdidOpenParamsTest', path: v:progpath})
  endfor
  # The registered server settings are normalized in place
  lsp.AddServer(servers)
  assert_equal([{buildMode: 'never'}, {}, {}],
	       servers->mapnew((_, server) => server.didOpenParams))
enddef

# Test for validating the traceLevel language server setting
def g:Test_AddServer_TraceLevel()
  var servers: list<dict<any>> = [
    {name: 'traceDebug', traceLevel: 'debug'},
    {name: 'traceVerbose', traceLevel: 'verbose'},
    {name: 'traceUnsupported', traceLevel: 'messages'},
    {name: 'traceNumber', traceLevel: 1},
    {name: 'traceDefault'}
  ]
  for server in servers
    server->extend({filetype: 'XtraceLevelTest', path: v:progpath})
  endfor
  # The registered server settings are normalized in place
  lsp.AddServer(servers)
  assert_equal(['debug', 'verbose', 'off', 'off', 'off'],
	       servers->mapnew((_, server) => server.traceLevel))
enddef

# Start the stub language server in stub_lspserver.py
def StartStubServer(logfile: string, extraArgs: list<string> = []): dict<any>
  delete(logfile)
  var lspserver = lserver.NewLspServer({
	name: 'stub',
	path: exepath('python3'),
	args: ['stub_lspserver.py', logfile] + extraArgs,
	clientCapabilities: {},
	customNotificationHandlers: {},
	customRequestHandlers: {},
	debug: false,
	features: {},
	forceOffsetEncoding: '',
	initializationOptions: {},
	languageId: '',
	processDiagHandler: StubDiagHandler,
	rootSearch: [],
	runIfSearch: [],
	runUnlessSearch: [],
	syncInit: false,
	traceLevel: 'off',
	workspaceConfig: {}
      })

  lspserver.startServer(bufnr())
  assert_true(lspserver.ready)

  return lspserver
enddef

# Wait for a job to exit and return its exit status (-2 if it didn't exit)
def WaitForJobExit(job: job): number
  for _ in range(500)
    if job->job_status() != 'run'
      return job->job_info().exitval
    endif

    sleep 10m
  endfor

  job->job_stop('kill')

  return -2
enddef

# Messages the stub language server received after the initialization
def StubServerStopLog(logfile: string): list<dict<any>>
  return logfile->readfile()
    ->map((_, line) => line->json_decode())
    ->filter((_, msg) => msg.method == 'shutdown' || msg.method == 'exit')
enddef

# Stopping a server sends "shutdown" without params and then "exit", doesn't
# block, doesn't kill the server and is silent.
def g:Test_StopServer_ShutdownAndExit()
  if exepath('python3')->empty()
    return
  endif

  var logfile = 'Xstub_stop.log'
  var lspserver = StartStubServer(logfile)
  var job = lspserver.job
  var stopped: list<bool> = []

  :messages clear
  lspserver.stopServer(() => {
    stopped->add(true)
  })

  assert_false(lspserver.running)
  assert_false(lspserver.ready)
  assert_equal([], stopped)

  assert_equal(0, WaitForJobExit(job))
  sleep 50m

  assert_equal([true], stopped)
  assert_notmatch('Warn:\|Error:', execute('messages'))

  assert_equal([
    {jsonrpc: '2.0', id: 2, method: 'shutdown'},
    {jsonrpc: '2.0', method: 'exit'}], StubServerStopLog(logfile))

  delete(logfile)
enddef

# A server ignoring "exit" stops when its stdin is closed
def g:Test_StopServer_ServerIgnoresExit()
  if exepath('python3')->empty()
    return
  endif

  var logfile = 'Xstub_stop.log'
  var lspserver = StartStubServer(logfile, ['--ignore-exit'])
  var job = lspserver.job

  :messages clear
  lspserver.stopServer()

  assert_equal(0, WaitForJobExit(job))
  assert_equal('', job->job_info().termsig)
  sleep 50m

  assert_notmatch('Warn:\|Error:', execute('messages'))

  assert_equal(['shutdown', 'exit'],
	       StubServerStopLog(logfile)->mapnew((_, msg) => msg.method))

  delete(logfile)
enddef

# The synchronous shutdown used when exiting Vim
def g:Test_ShutdownServer_Sync()
  if exepath('python3')->empty()
    return
  endif

  var logfile = 'Xstub_stop.log'
  var lspserver = StartStubServer(logfile)
  var job = lspserver.job

  :messages clear
  lspserver.shutdownServer(1000)
  lspserver.exitServer()

  assert_equal(0, WaitForJobExit(job))
  sleep 50m

  assert_notmatch('Warn:\|Error:', execute('messages'))

  assert_equal([
    {jsonrpc: '2.0', id: 2, method: 'shutdown'},
    {jsonrpc: '2.0', method: 'exit'}], StubServerStopLog(logfile))

  delete(logfile)
enddef

# A server exiting unexpectedly is reported
def g:Test_ServerExit_Unexpected()
  if exepath('python3')->empty()
    return
  endif

  var logfile = 'Xstub_stop.log'
  var lspserver = StartStubServer(logfile)
  var job = lspserver.job

  :messages clear
  job->job_stop('kill')

  WaitForJobExit(job)
  sleep 50m

  assert_match('LSP server (stub) exited with status', execute('messages'))
  assert_false(lspserver.running)

  delete(logfile)
enddef

# The LspServerExited autocommand is fired when a server exits unexpectedly,
# with the buffers attached to it, and not when it is stopped
def g:Test_LspServerExited_Autocmd()
  if exepath('python3')->empty()
    return
  endif

  g:exitEvents = []
  augroup LspServerExitedTest
    autocmd!
    autocmd User LspServerExited g:exitEvents->add(g:LspServerExitedContext->copy())
  augroup END

  var logfile = 'Xstub_stop.log'
  var other = MakeTestLspServer([])
  var lspserver = StartStubServer(logfile)
  :new Xexited1.txt
  var first = bufnr()
  :new Xexited2.txt
  var second = bufnr()
  :new Xexited3.txt
  var third = bufnr()
  buf.BufLspServerSet(first, lspserver)
  buf.BufLspServerSet(second, other)
  buf.BufLspServerSet(second, lspserver)
  buf.BufLspServerSet(third, other)

  lspserver.job->job_stop('kill')
  WaitForJobExit(lspserver.job)
  sleep 50m

  assert_equal(1, g:exitEvents->len())
  assert_equal('stub', g:exitEvents[0].server)
  assert_equal(lspserver.job->job_info().exitval, g:exitEvents[0].status)
  assert_equal([first, second], g:exitEvents[0].bufnrs->sort('n'))

  # Stopping it on purpose
  lspserver.startServer(first)
  assert_true(lspserver.ready)
  lspserver.stopServer()
  assert_equal(0, WaitForJobExit(lspserver.job))
  sleep 50m
  assert_equal(1, g:exitEvents->len())

  buf.BufLspServerRemove(first, lspserver)
  buf.BufLspServerRemove(second, lspserver)
  buf.BufLspServerRemove(second, other)
  buf.BufLspServerRemove(third, other)
  augroup LspServerExitedTest
    autocmd!
  augroup END
  unlet g:exitEvents g:LspServerExitedContext
  :%bw!
  delete(logfile)
enddef

# ":LspServer restart" starts the server again after it has exited and
# ":LspServer stop" removes the symbol highlights
def g:Test_RestartServer()
  if exepath('python3')->empty()
    return
  endif

  var logfile = 'Xstub_restart.log'
  delete(logfile)

  g:LspAddServer([{
    name: 'stubrestart',
    filetype: 'lspstubft',
    path: exepath('python3'),
    args: ['stub_lspserver.py', logfile]
  }])

  :new Xstub_restart.txt
  setlocal filetype=lspstubft

  var lspserver = lsp.Server()
  assert_true(lspserver.ready)
  var job = lspserver.job

  :messages clear
  :LspServer restart

  assert_equal(0, WaitForJobExit(job))
  sleep 100m

  assert_true(lspserver.running)
  assert_true(lspserver.ready)
  assert_notequal(job, lspserver.job)
  assert_equal('run', lspserver.job->job_status())
  assert_equal(lspserver.id, lsp.Server().id)

  assert_notmatch('Warn:\|Error:', execute('messages'))

  assert_equal(['initialize', 'initialized', 'shutdown', 'exit',
		'initialize', 'initialized'],
	       logfile->readfile()->map((_, line) => line->json_decode().method))

  # Stopping the server removes the symbol highlights
  setline(1, 'abc')
  prop_add(1, 1, {type: 'LspTextRef', length: 3})

  job = lspserver.job
  :LspServer stop

  assert_equal([], prop_list(1))
  assert_equal(0, WaitForJobExit(job))

  :%bw!
  delete(logfile)
enddef

# Create the directories Xroots/one and Xroots/two, each with a marker file, and
# register a stub server for each root.  The server writes its log file to its
# working directory.
def SetupRootServers(name: string, PerRoot: any): string
  var top = $'{getcwd()->resolve()}/Xroots'
  delete(top, 'rf')
  for dir in ['one', 'two']
    mkdir($'{top}/{dir}/sub', 'p')
    writefile([], $'{top}/{dir}/Xmarker')
  endfor

  g:LspAddServer([{
    name: name,
    filetype: $'{name}ft',
    path: exepath('python3'),
    args: [$'{getcwd()}/stub_lspserver.py', 'server.log'],
    rootSearch: ['Xmarker'],
    serverPerRoot: PerRoot
  }])
  return top
enddef

# Edit a file with the stub server "name" and return the attached server
def EditRootFile(name: string, fname: string): dict<any>
  exe $'silent edit {fname}'
  exe $'setlocal filetype={name}ft'
  if !lsp.Server()->empty()
    g:WaitForAssert(() => assert_true(lsp.Server().ready))
  endif
  return lsp.Server()
enddef

def RootServerMethods(root: string): list<string>
  return $'{root}/server.log'->readfile()
    ->mapnew((_, line) => line->json_decode().method)
    ->filter((_, method) => method !~ 'didChange')
enddef

# With "serverPerRoot" each root has its own server, running in the root
def g:Test_ServerPerRoot()
  if exepath('python3')->empty()
    return
  endif

  var top = SetupRootServers('stubroot', true)
  assert_false(g:LspServerRunning('stubrootft'))
  :LspShowAllServers
  assert_equal(1, getline(1, '$')->count("Server Name: 'stubroot'"))
  :bw!

  autocmd_add([{group: 'LSPTest', event: 'User', replace: true,
		pattern: 'LspServerReadystubroot',
		cmd: 'g:LSPTest_ready += 1'}])
  g:LSPTest_ready = 0

  :set hidden
  var one = EditRootFile('stubroot', $'{top}/one/a.txt')
  var two = EditRootFile('stubroot', $'{top}/two/a.txt')
  assert_equal(2, g:LSPTest_ready)
  assert_true(g:LspServerRunning('stubrootft'))
  assert_notequal(one.id, two.id)
  assert_equal(['stubroot', 'stubroot'], [one.name, two.name])
  assert_notequal(one.logfile, two.logfile)
  assert_equal(util.LspFileToUri($'{top}/one/'),
	       one.rpcInitializeRequest.rootUri)
  assert_equal(util.LspFileToUri($'{top}/two/'),
	       two.rpcInitializeRequest.rootUri)

  # Other files in the same root use the same server
  assert_equal(one.id, EditRootFile('stubroot', $'{top}/one/sub/b.txt').id)
  assert_equal(two.id, EditRootFile('stubroot', $'{top}/two/sub/b.txt').id)

  # The server of an attached buffer doesn't change with the root
  writefile([], $'{top}/two/sub/Xmarker')
  setlocal filetype=stubrootft
  assert_equal([two.id], buf.CurbufGetServers()->mapnew((_, s) => s.id))

  # The log files show the working directories of the servers
  for dir in ['one', 'two']
    assert_equal(['initialize', 'initialized'],
		 RootServerMethods($'{top}/{dir}'))
  endfor

  :messages clear
  :LspServer show status
  assert_match($"LSP server 'stubroot' for '{top}/two' is running",
	       execute('messages'))
  :LspShowAllServers
  var lines = getline(1, '$')
  assert_equal(2, lines->count("Server Name: 'stubroot'"))
  assert_equal(3, lines->count($"Server Root: '{top}/one'"))
  assert_equal(3, lines->count($"Server Root: '{top}/two'"))
  :bw!

  # A crash affects only one of the servers
  one.job->job_stop('kill')
  g:WaitForAssert(() => assert_false(one.running))
  assert_true(two.running)
  assert_true(g:LspServerRunning('stubrootft'))
  EditRootFile('stubroot', $'{top}/one/c.txt')
  assert_true(one.running)

  # Exiting Vim stops all the servers
  lsp.FastShutdownExitAllServers()
  assert_equal(0, WaitForJobExit(one.job))
  assert_equal(0, WaitForJobExit(two.job))
  assert_false(g:LspServerRunning('stubrootft'))

  autocmd_delete([{group: 'LSPTest'}])
  unlet g:LSPTest_ready
  :set hidden&
  :%bw!
  delete(top, 'rf')
enddef

# "serverPerRoot" can be a function that returns the root
def g:Test_ServerPerRoot_Funcref()
  if exepath('python3')->empty()
    return
  endif

  var top = SetupRootServers('stubrootfn', (bnr: number): string => {
    var name = bnr->bufname()->fnamemodify(':p')
    return name =~ 'none' ? '' : name->matchstr('.*Xroots/[^/]*/')
  })
  :set hidden

  # An empty string means no server
  assert_equal({}, EditRootFile('stubrootfn', $'{top}/one/none.txt'))

  var one = EditRootFile('stubrootfn', $'{top}/one/a.txt')
  assert_equal($'{top}/one', one.root)
  assert_equal(['initialize', 'initialized'], RootServerMethods($'{top}/one'))

  # Two names for one directory
  if has('unix')
    system($'ln -s one {top}/link')
    assert_equal(one.id, EditRootFile('stubrootfn', $'{top}/link/b.txt').id)
  endif

  # A directory which doesn't exist yet
  var three = EditRootFile('stubrootfn', $'{top}/three/a.txt')
  assert_equal($'{top}/three', three.root)
  assert_true(three.running)
  delete('server.log')

  lsp.FastShutdownExitAllServers()
  WaitForJobExit(three.job)
  delete('server.log')

  :messages clear
  g:LspAddServer([{name: 'stubrootbad', filetype: 'stubrootbadft',
		   path: exepath('python3'), serverPerRoot: 'Xmarker'}])
  assert_match('Setting of serverPerRoot Xmarker is not a Boolean',
	       execute('messages'))
  v:errmsg = ''

  :set hidden&
  :%bw!
  delete(top, 'rf')
enddef

# A root reached through a symbolic link keeps the name used by its buffers
def g:Test_ServerPerRoot_SymbolicLink()
  if exepath('python3')->empty() || !has('unix')
    return
  endif

  # Not "rootSearch": the current directory is above the link here, so findfile()
  # returns a relative name, and making that a full name resolves the link
  var top = SetupRootServers('stubrootlink', (bnr: number): string =>
    bnr->bufname()->fnamemodify(':p')->matchstr('.*Xroots/[^/]*/'))
  system($'ln -s one {top}/link')
  :set hidden

  var link = EditRootFile('stubrootlink', $'{top}/link/a.txt')
  assert_equal($'{top}/link', link.root)
  assert_equal(util.LspFileToUri($'{top}/link/'),
	       link.rpcInitializeRequest.rootUri)
  assert_equal(0, util.LspBufnrToUri(bufnr())
    ->stridx(link.rpcInitializeRequest.rootUri))
  assert_equal(['initialize', 'initialized'], RootServerMethods($'{top}/one'))

  # The other name still uses the same server
  assert_equal(link.id, EditRootFile('stubrootlink', $'{top}/one/b.txt').id)

  lsp.FastShutdownExitAllServers()
  WaitForJobExit(link.job)
  :set hidden&
  :%bw!
  delete(top, 'rf')
enddef

# An error in the "serverPerRoot" function doesn't affect the other servers
def g:Test_ServerPerRoot_FuncrefError()
  if exepath('python3')->empty()
    return
  endif

  var top = SetupRootServers('stubrooterr', (bnr: number): string => {
    throw 'no root today'
  })
  g:LspAddServer([{
    name: 'stubother',
    filetype: 'stubrooterrft',
    path: exepath('python3'),
    args: ['stub_lspserver.py', $'{top}/other.log']
  }])

  :messages clear
  assert_equal('stubother',
	       EditRootFile('stubrooterr', $'{top}/one/a.txt')->get('name', ''))
  assert_equal(1, buf.CurbufGetServers()->len())
  assert_match('serverPerRoot .*stubrooterr.*no root today',
	       execute('messages'))
  v:errmsg = ''

  var other = lsp.Server()
  lsp.FastShutdownExitAllServers()
  if !other->empty()
    WaitForJobExit(other.job)
  endif
  :%bw!
  delete(top, 'rf')
enddef

# Changing a definition after adding it doesn't affect the servers for new roots
def g:Test_ServerPerRoot_DefinitionIsCopied()
  if exepath('python3')->empty()
    return
  endif

  var top = SetupRootServers('stubrootunused', true)
  var definition = {
    name: 'stubrootcopy',
    filetype: 'stubrootcopyft',
    path: exepath('python3'),
    args: [$'{getcwd()}/stub_lspserver.py', 'server.log'],
    rootSearch: ['Xmarker'],
    initializationOptions: {value: 1},
    serverPerRoot: true
  }
  g:LspAddServer([definition])
  definition.initializationOptions.value = 2
  definition.name = 'changed'

  var one = EditRootFile('stubrootcopy', $'{top}/one/a.txt')
  assert_equal('stubrootcopy', one.name)
  assert_equal({value: 1}, one.rpcInitializeRequest.initializationOptions)

  lsp.FastShutdownExitAllServers()
  WaitForJobExit(one.job)
  :%bw!
  delete(top, 'rf')
enddef

# ":LspServer" restart, stop and start leave the servers of other roots alone
def g:Test_ServerPerRoot_RestartStopStart()
  if exepath('python3')->empty()
    return
  endif

  var top = SetupRootServers('stubrootcmd', true)
  # A server shared by all the roots
  g:LspAddServer([{
    name: 'stubshared',
    filetype: 'stubrootcmdft',
    path: exepath('python3'),
    args: ['stub_lspserver.py', $'{top}/shared.log']
  }])
  var Attached = (bnr: number): list<string> => buf.BufLspServersGet(bnr)
    ->mapnew((_, lspserver) => lspserver.name)
  :set hidden

  EditRootFile('stubrootcmd', $'{top}/two/a.txt')
  var twoBnr = bufnr()
  EditRootFile('stubrootcmd', $'{top}/one/a.txt')
  var oneBnr = bufnr()
  var one = buf.CurbufGetServerByName('stubrootcmd')
  var two = buf.BufLspServersGet(twoBnr)
    ->copy()->filter((_, lspserver) => lspserver.name == 'stubrootcmd')[0]
  g:WaitForAssert(() => assert_true(one.ready && two.ready))
  var oneJob = one.job
  var twoJob = two.job

  :LspServer restart
  assert_equal(0, WaitForJobExit(oneJob))
  g:WaitForAssert(() => assert_true(one.ready))
  assert_notequal(oneJob, one.job)
  assert_equal(twoJob, two.job)
  assert_equal('run', twoJob->job_status())
  g:WaitForAssert(() => assert_equal(2, Attached(oneBnr)->len()))
  g:WaitForAssert(() => assert_equal(2, Attached(twoBnr)->len()))

  oneJob = one.job
  :LspServer stop
  assert_equal(0, WaitForJobExit(oneJob))
  assert_equal(twoJob, two.job)
  assert_equal('run', twoJob->job_status())
  assert_equal([], Attached(oneBnr))
  # The shared server is stopped for all the buffers
  assert_equal(['stubrootcmd'], Attached(twoBnr))

  # New files don't start the stopped server
  assert_equal({}, EditRootFile('stubrootcmd', $'{top}/one/b.txt'))
  assert_equal(two.id, EditRootFile('stubrootcmd', $'{top}/two/b.txt').id)

  exe $'buffer {oneBnr}'
  :LspServer start
  g:WaitForAssert(() => assert_true(one.ready))
  assert_equal(2, Attached(oneBnr)->len())
  assert_equal(2, Attached(twoBnr)->len())
  assert_equal(twoJob, two.job)

  lsp.FastShutdownExitAllServers()
  WaitForJobExit(two.job)
  :set hidden&
  :%bw!
  delete(top, 'rf')
enddef

# Without a shared server, other roots don't even see their files closed
def g:Test_ServerPerRoot_RestartKeepsOtherFilesOpen()
  if exepath('python3')->empty()
    return
  endif

  var top = SetupRootServers('stubrootopen', true)
  :set hidden
  var two = EditRootFile('stubrootopen', $'{top}/two/a.txt')
  # The stub server doesn't ask for "didOpen"
  var closed: list<number> = []
  two.textdocDidClose = (bnr: number) => {
    closed->add(bnr)
  }
  var one = EditRootFile('stubrootopen', $'{top}/one/a.txt')
  var job = one.job

  :LspServer restart
  WaitForJobExit(job)
  g:WaitForAssert(() => assert_true(one.ready))
  :LspServer stop
  assert_equal([], closed)

  lsp.FastShutdownExitAllServers()
  WaitForJobExit(two.job)
  :set hidden&
  :%bw!
  delete(top, 'rf')
enddef

# processDiagHandler gets the buffer number if it takes a second argument
def g:Test_ProcessDiagHandler_BufferNumber()
  g:LspOptionsSet({autoHighlightDiags: false})
  silent! edit XdiagHandler.c
  setline(1, 'abc')
  var diags = [{range: {start: {line: 0, character: 0},
			end: {line: 0, character: 1}},
		severity: 1, message: 'one'}]
  var uri = util.LspBufnrToUri(bufnr())

  var calls: list<any> = []
  var diagHandlers = [
    (d) => {
      calls->add([d->len()])
      return d
    },
    (d, bnr) => {
      calls->add([d->len(), bnr])
      return d
    }
  ]
  for Handler in diagHandlers
    var lspserver = lserver.NewLspServer({
	name: 'diaghandler', path: '', args: [], clientCapabilities: {},
	customNotificationHandlers: {}, customRequestHandlers: {},
	debug: false, features: {}, forceOffsetEncoding: '',
	initializationOptions: {}, languageId: '',
	processDiagHandler: Handler, rootSearch: [], runIfSearch: [],
	runUnlessSearch: [], syncInit: false, traceLevel: 'off',
	workspaceConfig: {}
      })
    lspserver.featureEnabled = (_) => true
    diag.DiagNotification(lspserver, uri, diags->deepcopy(), 'push')
  endfor
  var expected: list<any> = [[1], [1]]
  if has('patch-9.1.0547')
    expected[1]->add(bufnr())
  else
    # The arity of the handler is not known
    expected->remove(1)
    calls = calls[0 : 0]
  endif
  assert_equal(expected, calls)

  ClearBufferDiagnostics()
  :%bw!
enddef

# processDiagHandler gets what the diagnostics came in if it takes a third
# argument
def g:Test_ProcessDiagHandler_Params()
  g:LspOptionsSet({autoHighlightDiags: false})
  silent! edit XdiagHandlerParams.c
  setline(1, 'abc')
  var diags = [{range: {start: {line: 0, character: 0},
			end: {line: 0, character: 1}},
		severity: 1, message: 'one'}]
  var params = {uri: util.LspBufnrToUri(bufnr()), version: 7,
		diagnostics: diags, extra: 'yes'}

  var calls: list<any> = []
  var kept: list<dict<any>> = []
  var diagHandlers = [
    (d, bnr) => {
      calls->add([bnr])
      return d
    },
    (d, bnr, p) => {
      calls->add([bnr, p.version, p->get('extra')])
      # Such as for a server that sends only what is new
      kept = kept + d
      return kept
    },
    (d, ...rest) => {
      calls->add([rest[0], rest[1].version, rest->len()])
      return d
    }
  ]
  for Handler in diagHandlers
    var lspserver = MakeTestLspServer([])
    lspserver.featureEnabled = (_) => true
    lspserver.processDiagHandler = Handler
    lspserver.processDiagHandlerArgs = lserver.DiagHandlerArgs(Handler)
    handlers.ProcessNotif(lspserver, {
      method: 'textDocument/publishDiagnostics', params: params->deepcopy()})
    if Handler == diagHandlers[1] && has('patch-9.1.0547')
      params.diagnostics[0].message = 'two'
      handlers.ProcessNotif(lspserver, {
	method: 'textDocument/publishDiagnostics', params: params->deepcopy()})
      assert_equal(['one', 'two'], diag.GetDiagsByLine(bufnr(), 1, lspserver)
				      ->mapnew((_, d) => d.message))
      calls->remove(-1)
    endif
    diag.DiagRemoveFile(bufnr())
  endfor
  if has('patch-9.1.0547')
    assert_equal([[bufnr()], [bufnr(), 7, 'yes'], [bufnr(), 7, 2]], calls)
  endif

  ClearBufferDiagnostics()
  :%bw!
enddef

# The same diagnostics for the same text leave the signs alone
def g:Test_SameDiagsAreNotRedrawn()
  if prop_type_get('LspDiagInlineError')->empty()
    diag.InitOnce()
  endif
  :silent! edit XsameDiags.c
  setline(1, ['one', 'two', 'three'])
  var lspserver = MakeTestLspServer([])
  lspserver.featureEnabled = (_) => true
  g:LspOptionsSet({autoHighlightDiags: true})
  var uri = util.LspBufnrToUri(bufnr())
  var Signs = () => sign_getplaced(bufnr(), {group: 'LSPDiag'})[0].signs
			->mapnew((_, s) => s.id)
  var Notify = (lnums: list<number>) => {
    diag.DiagNotification(lspserver, uri,
      lnums->mapnew((_, n) => MakeDiag(n, 1, $'error {n}')), 'push')
  }
  var updates = [0]
  g:LspSameDiagsUpdates = updates
  augroup SameDiags
    autocmd User LspDiagsUpdated g:LspSameDiagsUpdates[0] += 1
  augroup END

  Notify([1, 9])
  var signs = Signs()
  assert_equal(2, signs->len())
  Notify([1, 9])
  assert_equal(signs, Signs())
  # User scripts are still told
  assert_equal(2, updates[0])

  Notify([1])
  assert_equal(1, Signs()->len())
  Notify([])
  assert_equal([], Signs())
  Notify([1])
  assert_equal(1, Signs()->len())

  # An edit can move or remove signs
  sign_unplace('LSPDiag', {buffer: bufnr()})
  setline(2, 'changed')
  Notify([1])
  assert_equal(1, Signs()->len())

  # Leaving insert mode with CTRL-C doesn't fire InsertLeave
  Notify([])
  g:LspSameDiagsNotify = () => Notify([2])
  feedkeys("i\<Cmd>call g:LspSameDiagsNotify()\<CR>\<C-C>", 'xt')
  assert_equal([], Signs())
  Notify([2])
  assert_equal(1, Signs()->len())
  unlet g:LspSameDiagsNotify

  # A message from another server after the buffer has become shorter
  var SignLines = () => sign_getplaced(bufnr(), {group: 'LSPDiag'})[0].signs
			->mapnew((_, s) => s.lnum)
  var lspserver2 = MakeTestLspServer([])
  lspserver2.id = lspserver.id + 1000
  lspserver2.featureEnabled = (_) => true
  Notify([9])
  assert_equal([3], SignLines())
  :3delete
  diag.DiagNotification(lspserver2, uri, [], 'push')
  Notify([9])
  assert_equal([2], SignLines())
  assert_equal(1, diag.GetDiagsByLine(bufnr(), 2)->len())

  autocmd! SameDiags
  augroup! SameDiags
  unlet g:LspSameDiagsUpdates
  ClearBufferDiagnostics()
  :%bw!
enddef

# Run "Fn" with a stub language server that holds back its replies until
# StubReply() is called.  Edits Xgoto.txt with the cursor on "two" and turns
# off the "g:LSPTest" shortcut, so that rpc_a() is really asynchronous.
var stubGotoCount = 0
def WithHoldingServer(Fn: func(dict<any>), extraArgs: list<string> = [])
  if exepath('python3')->empty()
    return
  endif

  stubGotoCount += 1
  var ftype = $'lspstubgoto{stubGotoCount}'
  var logfile = 'Xstub_goto.log'
  delete(logfile)
  g:LspAddServer([{
    name: ftype,
    filetype: ftype,
    path: exepath('python3'),
    args: ['stub_lspserver.py', logfile, '--hold'] + extraArgs
  }])

  writefile(['one two three', 'four five six', 'seven eight nine'],
	    'Xgoto.txt')
  writefile(['alpha', 'beta gamma', 'delta'], 'Xgoto_target.txt')
  :silent edit Xgoto.txt
  &filetype = ftype
  var lspserver = lsp.Server()
  assert_true(lspserver.ready)
  cursor(1, 5)
  settagstack(winnr(), {items: []})
  :messages clear

  g:LSPTest = false
  try
    Fn(lspserver)
  finally
    g:LSPTest = true
    popup_clear(true)
    var job = lspserver.job
    lspserver.stopServer()
    WaitForJobExit(job)
    :silent! :%bw!
    for fname in [logfile, 'Xgoto.txt', 'Xgoto_target.txt']
      delete(fname)
    endfor
  endtry
enddef

# A location in Xgoto_target.txt.  The line and column start at one.
def StubLocation(lnum: number, col: number): dict<any>
  var pos = {line: lnum - 1, character: col - 1}
  return {uri: util.LspFileToUri('Xgoto_target.txt'),
	  range: {start: pos, end: pos}}
enddef

# Have the stub server answer the request with index "request", and wait until
# Vim has seen the reply.
def StubReply(lspserver: dict<any>, request: number, reply: dict<any>)
  lspserver.sendNotification('stub/reply', {request: request, reply: reply})
  # The answer to this comes after the reply
  lspserver.rpc('stub/unknown', {}, {handleError: false})
  sleep 100m
enddef

# Messages the stub server received since it was started
def StubLog(): list<dict<any>>
  return 'Xstub_goto.log'->readfile()->map((_, line) => line->json_decode())
enddef

# Buffer name, line and column of the cursor
def CursorPlace(): list<any>
  return [bufname()->fnamemodify(':t'), line('.'), col('.')]
enddef

# :LspGotoDefinition doesn't wait for the reply
def g:Test_Goto_Async()
  WithHoldingServer((lspserver) => {
    :LspGotoDefinition
    assert_equal(['Xgoto.txt', 1, 5], CursorPlace())
    assert_equal([], gettagstack().items)

    StubReply(lspserver, 0, {result: StubLocation(2, 6)})
    assert_equal(['Xgoto_target.txt', 2, 6], CursorPlace())
    var items = gettagstack().items
    assert_equal(1, items->len())
    assert_equal('two', items[0].tagname)
    assert_equal([bufnr('Xgoto.txt'), 1, 5, 0], items[0].from)
    :execute "normal! \<C-T>"
    assert_equal(['Xgoto.txt', 1, 5], CursorPlace())
    assert_notmatch('Warn:\|Error:', execute('messages'))
  })
enddef

# The request is for the text as it is now
def g:Test_Goto_SendsPendingChanges()
  WithHoldingServer((lspserver) => {
    setline(1, 'changed two')
    cursor(1, 9)
    :LspGotoDefinition
    StubReply(lspserver, 0, {result: StubLocation(2, 6)})

    var log = StubLog()
    var methods = log->mapnew((_, msg) => msg.method)
    var changeIdx = methods->index('textDocument/didChange')
    assert_true(changeIdx != -1)
    assert_true(changeIdx < methods->index('textDocument/definition'))
    assert_match('^changed two\n',
		 log[changeIdx].params.contentChanges[0].text)
  })
enddef

# The command modifiers and the count belong to the command
def g:Test_Goto_ModsAndCount()
  WithHoldingServer((lspserver) => {
    var locations = [StubLocation(1, 1), StubLocation(2, 6),
		     StubLocation(3, 1)]
    :vert :2LspGotoDefinition
    assert_equal(1, winnr('$'))
    StubReply(lspserver, 0, {result: locations})
    assert_equal(['Xgoto_target.txt', 2, 6], CursorPlace())
    assert_equal(2, winnr('$'))
    assert_equal('row', winlayout()[0])
    :close

    :tab LspGotoTypeDef
    StubReply(lspserver, 1, {result: locations[2]})
    assert_equal(['Xgoto_target.txt', 3, 1], CursorPlace())
    assert_equal(2, tabpagenr('$'))
    :tabclose

    :silent LspGotoDefinition
    StubReply(lspserver, 2, {result: v:null})
    :silent LspShowReferences
    StubReply(lspserver, 3, {result: v:null})
    assert_notmatch('Warn:\|Error:', execute('messages'))
  })
enddef

# A reply is dropped when the user has gone on to something else
def g:Test_Goto_StaleReply()
  WithHoldingServer((lspserver) => {
    var request = 0
    var location = {result: StubLocation(2, 6)}

    # Reply in the state left by "ChangeState".  Nothing may happen.
    var Check = (what: string, ChangeState: func()) => {
      cursor(1, 5)
      :LspGotoDefinition
      ChangeState()
      var place = CursorPlace()
      var winid = win_getid()
      StubReply(lspserver, request, location)
      request += 1
      assert_equal(place, CursorPlace(), what)
      assert_equal(winid, win_getid(), what)
      assert_equal([], gettagstack().items, what)
    }

    Check('cursor moved', () => {
      cursor(1, 6)
    })
    Check('other text at the cursor', () => {
      setline(1, 'changed')
    })
    setline(1, 'one two three')
    :silent write
    Check('other window', () => {
      :new
    })
    :bwipe!
    Check('same buffer in another window', () => {
      :split
    })
    :close
    Check('other tab page', () => {
      :tabnew
    })
    :bwipe!
    Check('Visual mode', () => {
      :normal! v
    })
    :execute "normal! \<Esc>"
    Check('menu opened', () => {
      popup_menu(['a', 'b'], {})
    })
    popup_clear(true)
    Check('other buffer', () => {
      :enew
    })
    :silent buffer Xgoto.txt
    Check('buffer deleted', () => {
      :new
      :bwipe! Xgoto.txt
    })
    assert_notmatch('Warn:\|Error:', execute('messages'))
  })
enddef

# Nor does it interrupt typing
def g:Test_Goto_StaleReply_WhileTyping()
  WithHoldingServer((lspserver) => {
    var modes: list<string> = []
    var request = 0
    g:StubReplyNow = () => {
      modes->add(mode(1))
      StubReply(lspserver, request, {result: StubLocation(2, 6)})
      request += 1
      modes->add(bufname())
    }
    noremap! <F5> <Cmd>call g:StubReplyNow()<CR>
    onoremap <F5> <Cmd>call g:StubReplyNow()<CR>

    :LspGotoDefinition
    feedkeys("i\<F5>\<Esc>", 'xt')
    cursor(1, 5)
    :LspGotoDefinition
    feedkeys(":\<F5>\<Esc>", 'xt')
    :LspGotoDefinition
    feedkeys("d\<F5>\<Esc>", 'xt')
    assert_equal(['i', 'Xgoto.txt', 'c', 'Xgoto.txt', 'no', 'Xgoto.txt'],
		 modes)
    assert_equal([], gettagstack().items)

    unmap! <F5>
    ounmap <F5>
    unlet g:StubReplyNow
  })
enddef

# Something that opens by itself, such as a hover popup, doesn't stop the jump
def g:Test_Goto_InfoPopup()
  WithHoldingServer((lspserver) => {
    :LspGotoDefinition
    popup_atcursor('info', {moved: 'any', filter: (_, _) => false})
    popup_create('notice', {})
    StubReply(lspserver, 0, {result: StubLocation(2, 6)})
    assert_equal(['Xgoto_target.txt', 2, 6], CursorPlace())
  })
enddef

# A mapping can wait for the jump, also when it has more keys after that
def g:Test_Goto_WaitInMapping()
  WithHoldingServer((lspserver) => {
    g:StubReplyNow = () => {
      StubReply(lspserver, 0, {result: StubLocation(2, 6)})
    }
    nnoremap <F5> <Cmd>LspGotoDefinition<CR><Cmd>call g:StubReplyNow()<CR>0
    feedkeys("\<F5>", 'xt')
    assert_equal(['Xgoto_target.txt', 2, 1], CursorPlace())

    nunmap <F5>
    unlet g:StubReplyNow
  })
enddef

# A second request replaces the first
def g:Test_Goto_SecondRequestReplacesFirst()
  WithHoldingServer((lspserver) => {
    :LspGotoDefinition
    :LspGotoTypeDef
    StubReply(lspserver, 0, {result: StubLocation(1, 1)})
    assert_equal(['Xgoto.txt', 1, 5], CursorPlace())
    StubReply(lspserver, 1, {result: StubLocation(2, 6)})
    assert_equal(['Xgoto_target.txt', 2, 6], CursorPlace())
    assert_equal(1, gettagstack().items->len())

    var log = StubLog()
    var first = log->copy()
      ->filter((_, msg) => msg.method == 'textDocument/definition')[0]
    var cancels = log->filter((_, msg) => msg.method == '$/cancelRequest')
    assert_equal([{id: first.id}], cancels->mapnew((_, msg) => msg.params))

    # An answered request isn't cancelled, and an older one can't jump when it
    # is answered last.
    :execute "normal! \<C-T>"
    :LspGotoDefinition
    :LspShowReferences
    StubReply(lspserver, 3, {result: [StubLocation(1, 1)]})
    assert_equal('quickfix', &buftype)
    :lclose
    StubReply(lspserver, 2, {result: StubLocation(1, 1)})
    assert_equal(['Xgoto.txt', 1, 5], CursorPlace())
    assert_equal(2, StubLog()
      ->filter((_, msg) => msg.method == '$/cancelRequest')->len())
    assert_notmatch('Warn:\|Error:', execute('messages'))
  })
enddef

# An empty reply and an error both mean that there is no such symbol
def g:Test_Goto_NotFound()
  WithHoldingServer((lspserver) => {
    var request = 0
    for [cmd, what] in [['LspGotoDefinition', 'definition'],
			['LspPeekDefinition', 'definition'],
			['LspGotoDeclaration', 'declaration'],
			['LspGotoTypeDef', 'type definition'],
			['LspGotoImpl', 'implementation']]
      for reply in [{result: v:null}, {result: []},
		    {error: {code: -32603, message: 'broken'}}]
	:messages clear
	execute cmd
	StubReply(lspserver, request, reply)
	request += 1
	assert_equal([$'Warn: symbol {what} is not found'],
		     execute('messages')->split("\n")
		     ->filter((_, line) => line =~ 'Warn:\|Error:'))
	assert_equal(['Xgoto.txt', 1, 5], CursorPlace())
	assert_equal([], gettagstack().items)
      endfor
    endfor
  })
enddef

# The fallback to the tags file uses the count of the command
def g:Test_Goto_DefinitionFallback()
  WithHoldingServer((lspserver) => {
    writefile(["two\tXgoto_target.txt\t1", "two\tXgoto_target.txt\t3"],
	      'Xgoto_tags')
    var save_tags = &tags
    &tags = 'Xgoto_tags'
    g:LspOptionsSet({definitionFallback: true})
    nnoremap <F5> <Cmd>LspGotoDefinition<CR>

    :execute "normal 2\<F5>"
    StubReply(lspserver, 0, {result: v:null})
    assert_equal(['Xgoto_target.txt', 3], CursorPlace()[ : 1])
    assert_match('falling back to tags file', execute('messages'))

    nunmap <F5>
    g:LspOptionsSet({definitionFallback: false})
    &tags = save_tags
    delete('Xgoto_tags')
  })
enddef

# Several locations, and references
def g:Test_Goto_LocationLists()
  WithHoldingServer((lspserver) => {
    var locations = [StubLocation(1, 1), StubLocation(2, 6)]
    var request = 0
    for [cmd, title] in [
	['LspGotoDefinition', 'Definitions'],
	['LspShowReferences', 'Symbol References'],
	[$'call LspFindLocations("{lspserver.name}", v:false, "stub/locations")',
	 'Symbol Locations']]
      execute cmd
      assert_equal(1, winnr('$'))
      StubReply(lspserver, request, {result: locations})
      assert_equal('quickfix', &buftype, cmd)
      assert_equal(title, getloclist(0, {title: 0}).title)
      assert_equal([[1, 1], [2, 6]],
		   getloclist(0)->mapnew((_, item) => [item.lnum, item.col]))
      :lclose

      execute cmd
      cursor(2, 1)
      StubReply(lspserver, request + 1, {result: locations})
      assert_equal(1, winnr('$'), cmd)
      cursor(1, 5)
      request += 2
    endfor

    :messages clear
    :LspShowReferences
    StubReply(lspserver, request, {error: {code: -32603, message: 'broken'}})
    assert_match('Error: request textDocument/references failed (broken.*'
		 .. 'Warn: No references found', execute('messages'))
  })
enddef

# A reply that comes while Vim waits for another one is used afterwards, not in
# the middle of whatever is waiting
def g:Test_Goto_ReplyDuringBlockingRequest()
  WithHoldingServer((lspserver) => {
    :LspGotoDefinition
    lspserver.sendNotification('stub/reply',
	{request: 0, reply: {result: StubLocation(2, 6)}})
    lspserver.rpc('stub/unknown', {}, {handleError: false})
    assert_equal(['Xgoto.txt', 1, 5], CursorPlace())
    g:WaitForAssert(() => assert_equal(['Xgoto_target.txt', 2, 6],
				       CursorPlace()))
  })
enddef

# A request is cancelled only in the server process it was sent to
def g:Test_Goto_PendingWhenServerRestarts()
  WithHoldingServer((lspserver) => {
    :LspGotoDefinition
    var job = lspserver.job
    :LspServer restart
    assert_equal(0, WaitForJobExit(job))
    g:WaitForAssert(() => assert_true(lspserver.ready
				      && lspserver.job != job))
    :messages clear
    :LspGotoDefinition
    StubReply(lspserver, 0, {result: StubLocation(2, 6)})
    assert_equal(['Xgoto_target.txt', 2, 6], CursorPlace())
    assert_equal(0, StubLog()
      ->filter((_, msg) => msg.method == '$/cancelRequest')->len())
    assert_notmatch('Warn:\|Error:', execute('messages'))
  })
enddef

# A failed jump is reported, and so is a server that isn't there
def g:Test_Goto_Failure()
  WithHoldingServer((lspserver) => {
    augroup XgotoFail
      autocmd BufReadPre Xgoto_target.txt throw 'no entry'
    augroup END
    :LspGotoDefinition
    StubReply(lspserver, 0, {result: StubLocation(2, 6)})
    assert_match('Error detected while processing .*Xgoto_target.txt.*no entry',
		 execute('messages')->substitute("\n", ' ', 'g'))
    v:errmsg = ''
    autocmd! XgotoFail
    augroup! XgotoFail
  })

  WithHoldingServer((lspserver) => {
    lspserver.job->job_stop('kill')
    WaitForJobExit(lspserver.job)
    :messages clear
    lspserver.gotoDefinition(false, '', 0)
    assert_match('Warn: symbol definition is not found', execute('messages'))
  })
enddef

# When only the text has changed, the request is sent again, once
def g:Test_Goto_TextChanged()
  WithHoldingServer((lspserver) => {
    var Requests = () => StubLog()
      ->filter((_, msg) => msg.method == 'textDocument/definition')
      ->map((_, msg) => msg.params.position)

    # A formatter changes another line
    :LspGotoDefinition
    setline(3, 'formatted')
    StubReply(lspserver, 0, {result: StubLocation(1, 1)})
    assert_equal(['Xgoto.txt', 1, 5], CursorPlace())
    assert_equal(2, Requests()->len())
    StubReply(lspserver, 1, {result: StubLocation(2, 6)})
    assert_equal(['Xgoto_target.txt', 2, 6], CursorPlace())
    assert_equal([bufnr('Xgoto.txt'), 1, 5, 0], gettagstack().items[0].from)
    :execute "normal! \<C-T>"
    settagstack(winnr(), {items: []})

    # It moves the word, and the cursor with it
    :LspGotoDefinition
    append(0, 'inserted')
    setline(2, '  one two three')
    cursor(2, 7)
    StubReply(lspserver, 2, {result: StubLocation(1, 1)})
    assert_equal({line: 1, character: 6}, Requests()[-1])
    StubReply(lspserver, 3, {result: StubLocation(3, 1)})
    assert_equal(['Xgoto_target.txt', 3, 1], CursorPlace())
    :execute "normal! \<C-T>"
    settagstack(winnr(), {items: []})

    # The text changes twice
    :LspGotoDefinition
    setline(3, 'once')
    StubReply(lspserver, 4, {result: StubLocation(1, 1)})
    setline(3, 'twice')
    StubReply(lspserver, 5, {result: StubLocation(1, 1)})
    assert_equal(['Xgoto.txt', 2, 7], CursorPlace())
    assert_equal(6, Requests()->len())

    # The repeated request can be replaced too
    :LspGotoDefinition
    setline(3, 'three')
    StubReply(lspserver, 6, {result: StubLocation(1, 1)})
    :LspGotoDefinition
    StubReply(lspserver, 7, {result: StubLocation(1, 1)})
    assert_equal(['Xgoto.txt', 2, 7], CursorPlace())
    assert_equal(1, StubLog()
      ->filter((_, msg) => msg.method == '$/cancelRequest')->len())
    assert_equal([], gettagstack().items)
    assert_notmatch('Warn:\|Error:', execute('messages'))
  })
enddef

# In Insert mode the user changed the text
def g:Test_Goto_TextChanged_InsertMode()
  WithHoldingServer((lspserver) => {
    var places: list<any> = []
    g:StubReplyNow = () => {
      setline(3, 'typed')
      StubReply(lspserver, 0, {result: StubLocation(2, 6)})
      places->add([mode(1)] + CursorPlace())
    }
    inoremap <F5> <Cmd>LspGotoDefinition<CR><Cmd>call g:StubReplyNow()<CR>
    feedkeys("i\<F5>\<Esc>", 'xt')
    assert_equal([['i', 'Xgoto.txt', 1, 5]], places)
    assert_equal(1, StubLog()
      ->filter((_, msg) => msg.method == 'textDocument/definition')->len())

    iunmap <F5>
    unlet g:StubReplyNow
  })
enddef

# CTRL-O goes back to Insert mode before the reply comes
def g:Test_Goto_InsertModeCtrlO()
  WithHoldingServer((lspserver) => {
    var places: list<any> = []
    g:StubReplyNow = () => {
      places->add(mode(1))
      StubReply(lspserver, 0, {result: StubLocation(2, 6)})
      places->add(CursorPlace())
    }
    inoremap <F5> <C-O>:LspGotoDefinition<CR><Cmd>call g:StubReplyNow()<CR>
    feedkeys("i\<F5>\<Esc>", 'xt')
    assert_equal(['i', ['Xgoto_target.txt', 2, 6]], places)

    iunmap <F5>
    unlet g:StubReplyNow
  })
enddef

# Run "Fn" with the number of a terminal buffer, in which another Vim edits
# Xgoto.txt with a stub language server.  This is for what doesn't work in a
# test function: waiting for a key, and errors outside of a :try.
# "lines" is executed in that Vim.  It can use Reply(), which answers the first
# request, and Record(), which adds the state to the list from GotoVimState().
def WithGotoVim(lines: list<string>, Fn: func(number),
		extraArgs: list<string> = [])
  if exepath('python3')->empty() || !has('terminal')
    return
  endif

  var script =<< trim END
    vim9script
    set nocompatible hidden noswapfile
    source ../plugin/lsp.vim
    g:LspEnable()
    g:LspAddServer([{name: 'stub', filetype: 'lspstubvim',
      path: exepath('python3'),
      args: ['stub_lspserver.py', 'Xstub_goto.log', '--hold']}])
    edit Xgoto.txt
    set filetype=lspstubvim
    cursor(1, 5)
    var target = lsp#util#LspFileToUri('Xgoto_target.txt')
    g:events = []

    def Reply()
      var pos = {line: 1, character: 5}
      lsp#lsp#Server().sendNotification('stub/reply', {request: 0,
	reply: {result: {uri: target, range: {start: pos, end: pos}}}})
    enddef

    def Record()
      writefile([[mode(1), bufname()->fnamemodify(':t'), line('.'), col('.'),
	g:events, execute('messages')]->json_encode()], 'Xgoto_state', 'a')
    enddef

    timer_start(50, (timer) => {
      if g:LspServerReady()
	timer_stop(timer)
	writefile([], 'Xgoto_state')
      endif
    }, {repeat: -1})
  END
  script->map((_, line) => line->substitute("'--hold'",
    "'--hold'" .. extraArgs->mapnew((_, arg) => $", '{arg}'")->join(''), ''))
  writefile(script + lines, 'Xgoto_vim.vim')
  writefile(['one two three', 'four five six'], 'Xgoto.txt')
  writefile(['alpha', 'beta gamma'], 'Xgoto_target.txt')
  delete('Xgoto_state')

  var bnr = term_start([v:progpath, '-N', '-u', 'NONE', '-i', 'NONE', '-S',
			'Xgoto_vim.vim'], {term_rows: 15, term_cols: 70})
  g:WaitForAssert(() => assert_true(filereadable('Xgoto_state')))
  Fn(bnr)

  term_sendkeys(bnr, "\<CR>:qa!\<CR>")
  g:WaitForAssert(() => assert_equal('finished', term_getstatus(bnr)))
  :%bw!
  for fname in ['Xgoto_vim.vim', 'Xgoto_state', 'Xgoto.txt',
		'Xgoto_target.txt', 'Xstub_goto.log']
    delete(fname)
  endfor
enddef

def GotoVimState(): list<any>
  return 'Xgoto_state'->readfile()->map((_, line) => line->json_decode())
enddef

# A reply that comes during a hit-enter prompt is used after it
def g:Test_Goto_HitEnterPrompt()
  var lines =<< trim END
    def g:Goto()
      :LspGotoDefinition
      timer_start(200, (_) => Reply())
      timer_start(600, (_) => Record())
      echo "one\ntwo\nthree\nfour"
    enddef
    autocmd BufEnter Xgoto_target.txt timer_start(100, (_) => Record())
  END
  WithGotoVim(lines, (bnr) => {
    term_sendkeys(bnr, ":call Goto()\<CR>")
    g:WaitForAssert(() => assert_equal([['r', 'Xgoto.txt', 1, 5]],
			  GotoVimState()->map((_, state) => state[ : 3])))
    term_sendkeys(bnr, "\<CR>")
    g:WaitForAssert(() => assert_equal(['n', 'Xgoto_target.txt', 2, 6],
				       GotoVimState()->get(1, [])[ : 3]))
  })
enddef

# An error in an autocommand for the opened file doesn't abort the jump
def g:Test_Goto_AutocmdError()
  # In Vim9 script an error always stops the autocommands that follow
  var autocmds =<< trim END
    autocmd BufReadPost Xgoto_target.txt call NoSuchFunction()
    autocmd BufReadPost Xgoto_target.txt call add(g:events, 'read')
    autocmd BufEnter Xgoto_target.txt call add(g:events, 'enter')
  END
  writefile(autocmds, 'Xgoto_autocmds.vim')
  var lines =<< trim END
    source Xgoto_autocmds.vim
    def g:Goto()
      :LspGotoDefinition
      Reply()
    enddef
    command Record Record()
  END
  WithGotoVim(lines, (bnr) => {
    term_sendkeys(bnr, ":call Goto()\<CR>")
    g:WaitForAssert(() => assert_match('E117:', range(1, 15)
      ->mapnew((_, lnum) => bnr->term_getline(lnum))->join()))
    # The error can cause a hit-enter prompt
    term_sendkeys(bnr, "\<Esc>:Record\<CR>")
    g:WaitForAssert(() => assert_equal(1, GotoVimState()->len()))
    var state = GotoVimState()->get(0, [])
    assert_equal(['Xgoto_target.txt', 2, 6, ['read', 'enter']], state[1 : 4])
    # The user can see where the error is
    assert_match('Error detected while processing .*BufRead.*E117: '
		 .. 'Unknown function: NoSuchFunction',
		 state[5]->substitute("\n", ' ', 'g'))
  })
  delete('Xgoto_autocmds.vim')
enddef

# Run "Fn" in Insert mode, at the end of the line "text", with a stub language
# server that holds back its completion replies until StubReply() is called.
def WithCompletion(text: string, Fn: func(dict<any>), opts: dict<any> = {})
  var defaults = {completionMatcher: 'case', maxCompletionItems: 1000,
		  useBufferCompletion: false}
  WithHoldingServer((lspserver) => {
    g:LspOptionsSet(defaults->copy()->extend(opts))
    try
      setline(1, text)
      cursor(1, 1)
      g:StubCompletion = () => {
	Fn(lspserver)
      }
      inoremap <F5> <Cmd>call g:StubCompletion()<CR>
      feedkeys("A\<F5>\<Esc>", 'xt')
      assert_notmatch('Warn:\|Error:', execute('messages'))
    finally
      iunmap <F5>
      unlet g:StubCompletion
      g:LspOptionsSet(defaults)
    endtry
  }, ['--completion'])
enddef

# Set the text of the current line, with the cursor at the end, as if it was
# typed.  Vim doesn't trigger this event by itself in a test function.
def Typed(text: string)
  if pumvisible()
    # This event is only triggered without a menu
    []->complete(col('.'))
  endif
  setline('.', text)
  cursor(line('.'), text->len() + 1)
  doautocmd <nomodeline> TextChangedI
enddef

# Completion items with "labels"
def StubItems(labels: list<string>): list<dict<any>>
  return labels->mapnew((_, label) => ({label: label, kind: 6}))
enddef

# The words in the completion menu
def MenuWords(): list<string>
  return pumvisible()
    ? complete_info(['items']).items->mapnew((_, item) => item.word)
    : []
enddef

# Messages the stub server received, after waiting for it to see them all
def CompletionLog(): list<dict<any>>
  lsp.Server().rpc('stub/unknown', {}, {handleError: false})
  return StubLog()
enddef

# The completion requests which the stub server received, as the character of
# the position and the kind of trigger
def CompletionRequests(): list<list<number>>
  return CompletionLog()
    ->filter((_, msg) => msg.method == 'textDocument/completion')
    ->mapnew((_, msg) => [msg.params.position.character,
			  msg.params.context.triggerKind])
enddef

# The indexes of the completion requests which were cancelled
def CancelledRequests(): list<number>
  var ids = CompletionLog()
    ->filter((_, msg) => msg.method == 'textDocument/completion')
    ->mapnew((_, msg) => msg.id)
  return CompletionLog()
    ->filter((_, msg) => msg.method == '$/cancelRequest')
    ->mapnew((_, msg) => ids->index(msg.params.id))
enddef

# When a request has been pending for a while, no other is sent for the rest of
# the word.  The reply is used for what has been typed by then.
def g:Test_Completion_OneRequestPerWord()
  WithCompletion('', (lspserver) => {
    Typed('x f')
    sleep 120m
    Typed('x fo')
    Typed('x foo')
    assert_equal([], MenuWords())
    StubReply(lspserver, 0, {result: StubItems(['foob', 'fob', 'fooa', 'g'])})
    assert_equal(['fooa', 'foob'], MenuWords())
    assert_equal([[3, 1]], CompletionRequests())
    assert_equal([], CancelledRequests())
  })
enddef

# A request for less of the word is replaced when typing fast, as the reply can be
# much larger.  But a menu must appear in the end, also when typing on and on.
def g:Test_Completion_TypingFast()
  WithCompletion('', (lspserver) => {
    Typed('f')
    Typed('fo')
    assert_equal([0], CancelledRequests())
    sleep 120m
    Typed('foo')
    assert_equal([[1, 1], [2, 1]], CompletionRequests())
    StubReply(lspserver, 0, {result: StubItems(['fooa', 'fab'])})
    assert_equal([], MenuWords())
    StubReply(lspserver, 1, {result: StubItems(['fooa', 'foob', 'fob'])})
    assert_equal(['fooa', 'foob'], MenuWords())
  })
enddef

# When the user has gone on to another word, the request is cancelled and its
# reply is dropped.
def g:Test_Completion_StaleReply()
  WithCompletion('', (lspserver) => {
    Typed('f')
    Typed('f ')
    assert_equal([0], CancelledRequests())
    StubReply(lspserver, 0, {result: StubItems(['foo', 'fob'])})
    assert_equal([], MenuWords())

    # Also when there is a newer request.  An error isn't displayed.
    Typed('f b')
    Typed('f b.')
    Typed('f b.c')
    assert_equal([0, 1, 2], CancelledRequests())
    assert_equal([[1, 1], [3, 1], [4, 2], [5, 1]], CompletionRequests())
    StubReply(lspserver, 1, {result: StubItems(['bar', 'baz', 'cat'])})
    StubReply(lspserver, 2, {error: {code: -32603, message: 'gone'}})
    assert_equal([], MenuWords())
    StubReply(lspserver, 3, {result: StubItems(['cab', 'cat', 'dog'])})
    assert_equal(['cab', 'cat'], MenuWords())
  })
enddef

# A reply is dropped when something else has changed since the request
def g:Test_Completion_StaleReply_Moved()
  WithCompletion('', (lspserver) => {
    var request = 0
    var Check = (what: string, ChangeState: func()) => {
      Typed('f')
      ChangeState()
      StubReply(lspserver, request, {result: StubItems(['foo', 'fob'])})
      assert_equal([], MenuWords(), what)
      request += 1
      Typed('')
    }

    Check('cursor moved in the line', () => {
      setline(1, 'x f')
      cursor(1, 2)
    })
    Check('text before the word', () => {
      setline(1, 'x.f')
      cursor(1, 4)
    })
    Check('text after the word', () => {
      setline(1, 'fx')
      cursor(1, 2)
    })
    Check('shorter word', () => {
      setline(1, '')
    })
    Check('other line', () => {
      setline(2, 'f')
      cursor(2, 2)
    })
    cursor(1, 1)
    Check('other buffer', () => {
      :new
      setline(1, 'f')
      cursor(1, 2)
    })
    :bwipe!
  })
enddef

# Leaving Insert mode cancels the request
def g:Test_Completion_StaleReply_InsertLeave()
  WithHoldingServer((lspserver) => {
    setline(1, '')
    cursor(1, 1)
    g:StubCompletion = () => Typed('f')
    inoremap <F5> <Cmd>call g:StubCompletion()<CR>
    feedkeys("i\<F5>\<Esc>", 'xt')
    iunmap <F5>
    unlet g:StubCompletion
    StubReply(lspserver, 0, {result: StubItems(['foo', 'fob'])})
    assert_equal([0], CancelledRequests())
    assert_equal(['f'], getline(1, 1))
    assert_notmatch('Warn:\|Error:', execute('messages'))
  }, ['--completion'])
enddef

# An error for the pending request is displayed
def g:Test_Completion_Error()
  WithCompletion('', (lspserver) => {
    Typed('f')
    StubReply(lspserver, 0, {error: {code: -32603, message: 'broken'}})
    assert_match('Error: Completion failed: broken', execute('messages'))
    :messages clear

    # The server can cancel a request by itself
    Typed('fo')
    StubReply(lspserver, 1, {error: {code: -32800, message: ''}})
    assert_equal('', execute('messages')->trim())
  })
enddef

# When a server sends very large replies, don't wait for the one for the first
# letter of a word when there is more to go on.
def g:Test_Completion_LargeReply()
  WithCompletion('', (lspserver) => {
    var items = StubItems(range(6000)->mapnew((_, i) => $'foo{i}'))
    # Also when the large reply is not used
    Typed('f')
    Typed('f ')
    StubReply(lspserver, 0, {result: items})
    assert_equal([], MenuWords())

    Typed('f b')
    sleep 120m
    Typed('f ba')
    assert_equal([0, 1], CancelledRequests())
    StubReply(lspserver, 1, {result: items})
    assert_equal([], MenuWords())
    StubReply(lspserver, 2, {result: StubItems(['bat', 'bar'])})
    assert_equal(['bar', 'bat'], MenuWords())

    # But a menu must appear in the end, also when typing on and on
    Typed('f c')
    Typed('f ca')
    sleep 350m
    Typed('f cat')
    Typed('f catc')
    assert_equal([0, 1, 3], CancelledRequests())
    StubReply(lspserver, 4, {result: StubItems(['catch', 'cat', 'car'])})
    assert_equal(['catch'], MenuWords())

    Typed('f f')
    StubReply(lspserver, 5, {result: items})
    assert_equal(1000, MenuWords()->len())
    assert_equal(['foo0', 'foo1', 'foo10'], MenuWords()[ : 2])
  })
enddef

# Only the best items are in the menu when there are too many
def g:Test_Completion_MaxItems()
  for matcher in ['case', 'icase', 'fuzzy']
    WithCompletion('', (lspserver) => {
      var items: list<dict<any>> = []
      for i in range(20)
	items->add({label: $'fa{i}', sortText: printf('%02d', 40 - i)})
      endfor
      items->add({label: 'x', sortText: '00'})
      items->add({label: 'fz', sortText: '99', preselect: true})
      Typed('f')
      StubReply(lspserver, 0, {result: items->deepcopy()})
      # With fuzzy matching the items are in the order of the server
      assert_equal(matcher == 'fuzzy' ? ['fz', 'fa0', 'fa1', 'fa2', 'fa3']
		   : ['fz', 'fa19', 'fa18', 'fa17', 'fa16'],
		   MenuWords(), matcher)

      # No limit
      g:LspOptionsSet({maxCompletionItems: 0})
      Typed('')
      Typed('f')
      StubReply(lspserver, 1, {result: items->deepcopy()})
      assert_equal(21, MenuWords()->len())
    }, {maxCompletionItems: 5, completionMatcher: matcher})
  endfor
enddef

# When typing on with a menu that is not complete, the items which were left out
# are added, without another request.
def g:Test_Completion_MaxItems_Narrow()
  WithCompletion('', (lspserver) => {
    var labels = ['faa', 'fab', 'fac', 'fba', 'fbb', 'fbc', 'fbdx', 'fcc']
    Typed('f')
    StubReply(lspserver, 0, {result: StubItems(labels)})
    assert_equal(['faa', 'fab', 'fac'], MenuWords())

    # Vim itself has these keep the menu open and triggers TextChangedP
    setline(1, 'fb')
    cursor(1, 3)
    doautocmd <nomodeline> TextChangedP
    assert_equal(['fba', 'fbb', 'fbc'], MenuWords())

    setline(1, 'fbd')
    cursor(1, 4)
    doautocmd <nomodeline> TextChangedP
    assert_equal(['fbdx'], MenuWords())
    assert_equal([[1, 1]], CompletionRequests())
  }, {maxCompletionItems: 3})
enddef

# The items for a word are used again, until something else changes
def g:Test_Completion_Reuse()
  WithCompletion('', (lspserver) => {
    Typed('x f')
    StubReply(lspserver, 0, {result: StubItems(['foo', 'fob', 'fab'])})
    assert_equal(['fab', 'fob', 'foo'], MenuWords())
    Typed('x fo')
    assert_equal(['fob', 'foo'], MenuWords())
    Typed('x f')
    assert_equal(['fab', 'fob', 'foo'], MenuWords())
    assert_equal(1, CompletionRequests()->len())

    # When nothing matches, ask the server
    Typed('x fx')
    assert_equal([[3, 1], [4, 1]], CompletionRequests())
    StubReply(lspserver, 1, {result: StubItems(['fx1', 'fx2'])})
    assert_equal(['fx1', 'fx2'], MenuWords())

    # Not for a shorter word than the one in the request
    Typed('x f')
    assert_equal(3, CompletionRequests()->len())
    StubReply(lspserver, 2, {result: StubItems(['foo', 'fob'])})

    # Nor with different text around it, or lines added or removed
    Typed('y f')
    assert_equal(4, CompletionRequests()->len())
    StubReply(lspserver, 3, {result: StubItems(['foo', 'fob'])})
    append(1, 'f')
    Typed('y fo')
    assert_equal(5, CompletionRequests()->len())
    StubReply(lspserver, 4, {result: StubItems(['foo', 'fob'])})
    cursor(2, 1)
    Typed('fo')
    assert_equal(6, CompletionRequests()->len())
    StubReply(lspserver, 5, {result: StubItems(['foo', 'fob'])})

    # Nor when the user asks for completion
    completion.LspComplete(true)
    assert_equal(7, CompletionRequests()->len())
  })
enddef

# After a trigger character the server can leave out what there is only for a
# letter, as typescript-language-server does for the imports after "<"
def g:Test_Completion_Reuse_NotAfterTriggerChar()
  WithCompletion('', (lspserver) => {
    Typed('x.')
    Typed('x.f')
    assert_equal([[2, 2], [3, 1]], CompletionRequests())
    assert_equal([0], CancelledRequests())
    StubReply(lspserver, 0, {result: StubItems(['foo', 'bar'])})
    assert_equal([], MenuWords())
    StubReply(lspserver, 1, {result: StubItems(['foo', 'fob', 'fab'])})
    assert_equal(['fab', 'fob', 'foo'], MenuWords())
  })
enddef

# An incomplete reply is displayed, but the server is asked for more
def g:Test_Completion_Reuse_NotIncomplete()
  WithCompletion('', (lspserver) => {
    Typed('f')
    sleep 120m
    Typed('fo')
    StubReply(lspserver, 0, {result: {
      isIncomplete: true, items: StubItems(['foo', 'fob', 'fab'])}})
    assert_equal(['fob', 'foo'], MenuWords())
    assert_equal([[1, 1], [2, 3]], CompletionRequests())
    StubReply(lspserver, 1, {result: {
      isIncomplete: true, items: StubItems(['foo', 'fob', 'fof'])}})
    assert_equal(['fob', 'fof', 'foo'], MenuWords())
    assert_equal(2, CompletionRequests()->len())
    Typed('foo')
    assert_equal([3, 3], CompletionRequests()[-1])
  })
enddef

# A reply doesn't take away the item that the user has selected in the menu
def g:Test_Completion_ReplyWithSelectedItem()
  WithCompletion('', (lspserver) => {
    Typed('f')
    sleep 120m
    Typed('fo')
    StubReply(lspserver, 0, {result: {
      isIncomplete: true, items: StubItems(['fob', 'fobs'])}})
    g:StubReplyNow = () => {
      StubReply(lspserver, 1, {result: StubItems(['fob', 'fobs', 'fobx'])})
      g:selected = [complete_info(['selected']).selected, getline('.')]
    }
    inoremap <F6> <Cmd>call g:StubReplyNow()<CR>
    # Runs after this, still in Insert mode
    feedkeys("\<C-N>\<F6>", 'i')
  })
  iunmap <F6>
  assert_equal([0, 'fob'], g:selected)
  unlet g:StubReplyNow g:selected
enddef

# Omni-completion waits for its own reply, and has all the items
def g:Test_Completion_Omni()
  WithCompletion('', (lspserver) => {
    Typed('f')
    assert_equal(0, g:LspOmniFunc(1, ''))
    assert_true(g:LspOmniCompletePending())
    assert_equal([0], CancelledRequests())
    StubReply(lspserver, 0, {result: StubItems(['old'])})
    assert_true(g:LspOmniCompletePending())
    StubReply(lspserver, 1, {result: StubItems(['fb', 'fc', 'fa', 'g'])})
    assert_false(g:LspOmniCompletePending())
    assert_equal(['fa', 'fb', 'fc'],
		 g:LspOmniFunc(0, 'f')->mapnew((_, item) => item.word))
  }, {maxCompletionItems: 2})
enddef

# In a Vim in a terminal, where the keys and the events are real: Vim narrows
# the menu, and what was left out is added.
def g:Test_Completion_RealKeys()
  var lines =<< trim END
    g:LspOptionsSet({maxCompletionItems: 3})
    def g:Menu(): list<string>
      return pumvisible() ? complete_info(['items', 'selected']).items
	->mapnew((_, item) => item.word) : []
    enddef
    def Answer()
      lsp#lsp#Server().sendNotification('stub/reply', {request: 0,
	reply: {result: ['faa', 'fab', 'fac', 'fba', 'fbb', 'fbc', 'fbcd']
	  ->mapnew((_, label) => ({label: label}))}})
    enddef
    def State()
      g:events = [g:Menu(), getline('.')]
      Record()
    enddef
    inoremap <F2> <Cmd>call <SID>Answer()<CR>
    inoremap <F3> <Cmd>call <SID>State()<CR>
  END
  WithGotoVim(lines, (bnr) => {
    var count = 0
    # Send keys, and then look at the menu
    var Check = (keys: string, expected: list<any>) => {
      for key in keys->split('\zs')
	term_sendkeys(bnr, key)
	sleep 50m
      endfor
      count += 1
      term_sendkeys(bnr, "\<F3>")
      g:WaitForAssert(() => assert_equal(count, GotoVimState()->len()))
      assert_equal(expected, GotoVimState()[-1][4])
    }
    term_sendkeys(bnr, "of")
    sleep 200m
    term_sendkeys(bnr, "\<F2>")
    sleep 200m
    Check('', [['faa', 'fab', 'fac'], 'f'])
    Check('b', [['fba', 'fbb', 'fbc'], 'fb'])
    # Selecting an item changes the text, but not the menu
    Check("\<C-N>\<C-N>", [['fba', 'fbb', 'fbc'], 'fbb'])
    Check("\<C-P>\<C-P>", [['fba', 'fbb', 'fbc'], 'fb'])
    Check('c', [['fbc', 'fbcd'], 'fbc'])
    assert_equal(1, StubLog()
      ->filter((_, msg) => msg.method == 'textDocument/completion')->len())
    term_sendkeys(bnr, "\<Esc>")
  }, ['--completion'])
enddef

# Vim script for WithGotoVim(), to answer completion requests and to look at the
# menu.  "setup" is done before the server is ready.
def CompletionVimLines(labels: list<string>, setup: list<string>): list<string>
  var lines =<< trim END
    # For the last request
    def Answer()
      lsp#lsp#Server().sendNotification('stub/reply', {request: -1,
	reply: {result: labels->mapnew((_, label) => ({label: label}))}})
    enddef
    def State()
      g:events = [pumvisible() ? complete_info(['matches']).matches
	->mapnew((_, item) => item.word) : [], getline(1, '$'), &completeopt]
      Record()
    enddef
    :%delete _
    inoremap <F2> <Cmd>call <SID>Answer()<CR>
    inoremap <F3> <Cmd>call <SID>State()<CR>
  END
  return setup + [$'const labels = {labels->string()}'] + lines
enddef

# Type "keys" in the Vim of terminal buffer "bnr", "delay" milliseconds apart.
# Each item in "keys" is one key, or more that are typed at once.
def TypeKeys(bnr: number, keys: list<string>, delay: number = 60)
  for key in keys
    term_sendkeys(bnr, key)
    exe $'sleep {delay}m'
  endfor
enddef

# The completion menu, the lines and 'completeopt' in the other Vim
def MenuAndLines(bnr: number): list<any>
  var count = GotoVimState()->len()
  term_sendkeys(bnr, "\<F3>")
  g:WaitForAssert(() => assert_equal(count + 1, GotoVimState()->len()))
  return GotoVimState()[-1][4]
enddef

# <Enter> does the same after typing on in a menu that is not complete as in one
# that is: start a new line when no item is selected.
def g:Test_Completion_MaxItems_Enter()
  var labels = ['faa', 'fab', 'fac', 'fba', 'fbb', 'fbc', 'fbcd', 'fca']
  for noNewline in [true, false]
    var results: list<list<any>> = []
    for maxItems in [0, 3]
      var setup = [$'g:LspOptionsSet({{maxCompletionItems: {maxItems}, noNewlineInCompletion: {noNewline}}})']
      WithGotoVim(CompletionVimLines(labels, setup), (bnr) => {
	var result: list<any> = []
	# Type "keys" after opening the menu for "f", return the lines
	var Check = (keys: list<string>, delay: number) => {
	  TypeKeys(bnr, ["\<Esc>:%delete _\<CR>", 'i', 'f'])
	  sleep 60m
	  TypeKeys(bnr, ["\<F2>"])
	  sleep 100m
	  assert_equal(maxItems == 0 ? 8 : 3, MenuAndLines(bnr)[0]->len())
	  TypeKeys(bnr, keys, delay)
	  sleep 100m
	  result->add(MenuAndLines(bnr))
	}
	Check(['b', "\<CR>"], 60)
	Check(['b', "\<CR>", "\<CR>"], 60)
	Check(['b', 'c', "\<CR>"], 60)
	Check(['c', "\<CR>"], 60)
	Check(["b\<CR>"], 60)
	Check(["b\<CR>new"], 60)
	Check(['b', "\<CR>", 'n', 'e', 'w'], 5)
	Check(['b', "\<CR>", 'n', 'e', 'w'], 30)
	Check(['b', "\<Down>", "\<CR>"], 60)
	Check(['b', "\<Down>", "\<CR>", "\<CR>"], 60)
	Check(['b', "\<C-N>", "\<CR>"], 60)
	Check(['b', "\<Down>", "\<Up>", "\<CR>"], 60)
	Check(['b', "\<C-Y>", "\<CR>"], 60)
	Check(['b', "\<C-E>", "\<CR>"], 60)
	# The next item is selected when the selected one no longer matches
	Check(["\<Down>", 'b', "\<CR>"], 60)
	Check(["\<Down>", 'b', 'c', "\<CR>"], 60)
	Check(["\<Down>", 'a', "\<CR>"], 60)
	Check(["\<Down>", "\<Down>", 'b', "\<Up>", "\<CR>"], 60)
	Check(["\<C-N>", "\<C-P>", 'b', "\<CR>"], 60)
	Check(["\<Down>", 'x', "\<CR>"], 60)
	# Without typing on
	Check(["\<CR>"], 60)
	TypeKeys(bnr, ["\<Esc>"])
	results->add(result)
      }, ['--completion'])
    endfor
    assert_equal(21, results[0]->len())
    assert_equal(['fb', ''], results[0][0][1])
    assert_equal(['fb', 'new'], results[0][5][1])
    assert_equal(noNewline ? ['fba'] : ['fba', ''], results[0][8][1])
    # No item is selected any more, or the menu is as it was opened
    assert_equal(['fb', ''], results[0][11][1])
    assert_equal(['f', ''], results[0][20][1])
    assert_match('noinsert,noselect', results[0][0][2])
    for i in range(results[0]->len())
      assert_equal(results[0][i], results[1][i], $'{noNewline} {i}')
    endfor
  endfor
enddef

# With "noNewlineInCompletion" a mapping of the user for <Enter> is kept
def g:Test_Completion_NoNewline_UserMapping()
  var setup =<< trim END
    g:LspOptionsSet({noNewlineInCompletion: true})
    inoremap <expr> <CR> pumvisible() ? "\<C-Y>mine" : "\<CR>"
  END
  WithGotoVim(CompletionVimLines(['foo', 'fob'], setup), (bnr) => {
    TypeKeys(bnr, ['i', 'f', "\<F2>"])
    sleep 100m
    assert_equal(['fob', 'foo'], MenuAndLines(bnr)[0])
    TypeKeys(bnr, ["\<CR>"])
    assert_equal(['fmine'], MenuAndLines(bnr)[1])
    TypeKeys(bnr, ["\<Esc>"])
  }, ['--completion'])
enddef

# Another menu that the user or a plugin has opened is left alone
def g:Test_Completion_MaxItems_OtherMenu()
  var labels = ['faa', 'fab', 'fac', 'foa', 'fob', 'foc']
  var setup =<< trim END
    g:LspOptionsSet({maxCompletionItems: 3, noNewlineInCompletion: true})
    inoremap <F4> <Cmd>call complete(col('.') - 1, ['fox', 'four', 'fix'])<CR>
    inoremap <F6> <Cmd>let g:other = v:true<CR>
    def OtherPlugin()
      if g:->get('other', false) && complete_info(['items']).items->len() == 3
	  && getline('.') =~ 'fo$'
	['foxes', 'forty', 'foil', 'folio']->complete(col('.') - 2)
      endif
    enddef
    autocmd TextChangedP * OtherPlugin()
  END
  WithGotoVim(CompletionVimLines(labels, setup), (bnr) => {
    TypeKeys(bnr, ['iforest fork', "\<CR>", 'f'])
    sleep 60m
    TypeKeys(bnr, ["\<F2>"])
    sleep 100m
    assert_equal(['faa', 'fab', 'fac'], MenuAndLines(bnr)[0])
    TypeKeys(bnr, ["\<C-X>\<C-N>"])
    assert_equal(['forest', 'fork'], MenuAndLines(bnr)[0])
    TypeKeys(bnr, ['o'])
    assert_equal(['forest', 'fork'], MenuAndLines(bnr)[0])

    TypeKeys(bnr, ["\<C-E>", "\<BS>"])
    sleep 100m
    assert_equal(['faa', 'fab', 'fac'], MenuAndLines(bnr)[0])
    TypeKeys(bnr, ["\<F4>"])
    assert_equal(['fox', 'four', 'fix'], MenuAndLines(bnr)[0])
    TypeKeys(bnr, ['o'])
    assert_equal(['fox', 'four'], MenuAndLines(bnr)[0])

    # A menu opened from an autocommand doesn't trigger CompleteDone
    TypeKeys(bnr, ["\<BS>"])
    sleep 100m
    assert_equal(['faa', 'fab', 'fac'], MenuAndLines(bnr)[0])
    TypeKeys(bnr, ["\<F6>", 'o'])
    TypeKeys(bnr, ['r'])
    assert_equal(['forty'], MenuAndLines(bnr)[0])
    TypeKeys(bnr, ["\<Esc>"])
  }, ['--completion'])
enddef

# After giving up on omni-completion by typing on, there is a menu for the next
# letter
def g:Test_Completion_OmniAbort()
  var setup =<< trim END
    g:LspOptionsSet({noNewlineInCompletion: true})
    set omnifunc=g:LspOmniFunc
  END
  WithGotoVim(CompletionVimLines(['foo', 'fob', 'fab'], setup), (bnr) => {
    TypeKeys(bnr, ['i', 'f', "\<C-X>\<C-O>", 'o'])
    sleep 200m
    TypeKeys(bnr, ["\<F2>"])
    sleep 100m
    assert_equal([['fob', 'foo'], ['fo']], MenuAndLines(bnr)[ : 1])
    TypeKeys(bnr, ["\<Esc>"])
  }, ['--completion'])
enddef

# The menu still appears after a command with CTRL-O
def g:Test_Completion_CtrlO()
  WithGotoVim(CompletionVimLines(['foo', 'fob', 'g'], []), (bnr) => {
    TypeKeys(bnr, ['i', 'f', "\<C-O>:let x = 1\<CR>"])
    TypeKeys(bnr, ["\<F2>"])
    sleep 100m
    assert_equal([['fob', 'foo'], ['f']], MenuAndLines(bnr)[ : 1])
    TypeKeys(bnr, ["\<Esc>"])
  }, ['--completion'])
enddef

# An item without "filterText" is matched with the text it inserts, or with its
# label if it is a snippet
def g:Test_Completion_FilterText()
  for matcher in ['case', 'icase', 'fuzzy']
    WithCompletion('', (lspserver) => {
      var items = [{label: 'clg', insertText: 'console.log($1)',
		    insertTextFormat: 2},
		   {label: 'log', insertText: 'clog($1)', insertTextFormat: 2},
		   {label: 'clear'},
		   {label: 'cls', insertText: 'console.clear'},
		   {label: '-clan', insertText: 'clan'},
		   {label: 'x', filterText: 'clx', insertText: 'y'},
		   {label: 'cly', filterText: 'nope'}]
      # "console.clear" is a fuzzy match for "cl"
      var expected = matcher == 'fuzzy' ? ['-clan', 'clear', 'clg', 'cls', 'x']
					: ['-clan', 'clear', 'clg', 'x']
      # Typed before the reply, and with the reply used again
      Typed('c')
      sleep 120m
      Typed('cl')
      StubReply(lspserver, 0, {result: items})
      var Labels = () => complete_info(['items']).items
	->mapnew((_, item) => item.user_data.label)->sort()
      assert_equal(expected, Labels(), matcher)
      Typed('c')
      Typed('cl')
      assert_equal(expected, Labels(), matcher)
      assert_equal(1, CompletionRequests()->len())
    }, {completionMatcher: matcher})
  endfor
enddef

# Some servers send null for a value that they could leave out
def g:Test_Completion_NullFields()
  var edit = {range: {start: {line: 0, character: 0},
		      end: {line: 0, character: 1}}, newText: 'fte'}
  for matcher in ['case', 'icase', 'fuzzy']
    for lazyDoc in [true, false]
      WithCompletion('', (lspserver) => {
	lspserver.completionLazyDoc = lazyDoc
	var items: list<dict<any>> = [{label: 'fob', sortText: null},
				      {label: 'foo', sortText: null}]
	for field in ['filterText', 'insertText', 'detail', 'documentation',
		      'labelDetails', 'kind', 'tags', 'preselect',
		      'insertTextFormat', 'insertTextMode', 'textEdit',
		      'additionalTextEdits', 'commitCharacters', 'command',
		      'data', 'deprecated', 'textEditText']
	  items->add({label: $'fz{field}', [field]: null})
	endfor
	items->add({label: 'fte', textEdit: edit, filterText: null,
		    insertText: null, sortText: null})
	Typed('f')
	StubReply(lspserver, 0, {result: items})
	assert_equal(items->mapnew((_, item) => item.label)->sort(),
		     MenuWords()->sort(), $'{matcher} {lazyDoc}')
	if matcher != 'fuzzy'
	  Typed('fo')
	  assert_equal(['fob', 'foo'], MenuWords())
	  Typed('ft')
	  assert_equal(['fte'], MenuWords())
	endif
      }, {completionMatcher: matcher})
    endfor
  endfor
enddef

# Starting the server again doesn't add the autocommands once more
def g:Test_Completion_Autocmds()
  WithHoldingServer((lspserver) => {
    var Count = () => autocmd_get({group: 'LSPBufferAutocmds'})
      ->filter((_, acmd) => acmd.cmd =~ 'Compl')->len()
    var count = Count()
    assert_true(count > 0)
    completion.BufferInit(lspserver, bufnr(), &filetype)
    completion.BufferInit(lspserver, bufnr(), &filetype)
    assert_equal(count, Count())
    # Others for the same event are still there
    assert_equal(1, autocmd_get({group: 'LSPBufferAutocmds',
				 event: 'InsertLeave'})
      ->filter((_, acmd) => acmd.cmd =~ 'LspLeftInsertMode')->len())
  }, ['--completion'])
enddef

# When the server never replies to a request, another is sent in the end
def g:Test_Completion_NoReply()
  WithCompletion('', (lspserver) => {
    Typed('f')
    sleep 150m
    Typed('fo')
    assert_equal(1, CompletionRequests()->len())
    sleep 3
    Typed('foo')
    assert_equal([[1, 1], [3, 1]], CompletionRequests())
    assert_equal([0], CancelledRequests())
    # Wait for this one again
    sleep 150m
    Typed('foob')
    assert_equal(2, CompletionRequests()->len())
    StubReply(lspserver, 1, {result: StubItems(['foobar', 'food'])})
    assert_equal(['foobar'], MenuWords())
  })
enddef

# A server for the maxDiagnostics tests, with a buffer named "fname" to use it
def MakeDiagServer(fname: string, maxDiags: number,
		   Handler: func = null_function): dict<any>
  g:LspOptionsSet({autoHighlightDiags: false, maxDiagnostics: maxDiags})
  exe $'silent! edit {fname}'
  setline(1, range(1, 20)->mapnew((_, n) => $'𝔸α line {n}'))
  var lspserver = MakeTestLspServer([])
  lspserver.featureEnabled = (_) => true
  lspserver.processDiagHandler = Handler
  lspserver.processDiagHandlerArgs = 1
  return lspserver
enddef

# A diagnostic on line "lnum", without a severity if that is 0
def MakeDiag(lnum: number, severity: number, message: string,
	     character: number = 0): dict<any>
  var d = {range: {start: {line: lnum - 1, character: character},
		   end: {line: lnum - 1, character: character + 1}},
	   message: message}
  return severity == 0 ? d : d->extend({severity: severity})
enddef

def BufDiagMessages(): list<string>
  return diag.GetDiagsForBuf()->mapnew((_, d) => d.message)
enddef

def CleanupDiagServer()
  g:LspOptionsSet({maxDiagnostics: 200})
  ClearBufferDiagnostics()
  :%bw!
enddef

# Over the limit, the most severe diagnostics are kept.  A diagnostic without a
# severity is an error.
def g:Test_MaxDiagnostics_KeepsMostSevere()
  var lspserver = MakeDiagServer('XmaxDiagSevere.c', 5)
  var uri = util.LspBufnrToUri(bufnr())
  var diags = [
    MakeDiag(1, 4, 'hint 1'), MakeDiag(2, 3, 'info 1'),
    MakeDiag(3, 2, 'warning 1'), MakeDiag(4, 4, 'hint 2'),
    MakeDiag(5, 2, 'warning 2'), MakeDiag(6, 1, 'error 1'),
    MakeDiag(7, 2, 'warning 3'), MakeDiag(8, 0, 'error 2'),
    MakeDiag(9, 2, 'warning 4'), MakeDiag(10, 1, 'error 3')]
  diag.DiagNotification(lspserver, uri, diags, 'push')
  # The first warnings are kept, and the result is in buffer order
  assert_equal(['warning 1', 'warning 2', 'error 1', 'error 2', 'error 3'],
	       BufDiagMessages())

  # Only the first errors are kept if there are too many
  diags = range(1, 8)->mapnew((_, n) => MakeDiag(n, n % 2, $'error {n}'))
  diags->insert(MakeDiag(9, 2, 'warning'))
  diag.DiagNotification(lspserver, uri, diags, 'push')
  assert_equal(range(1, 5)->mapnew((_, n) => $'error {n}'), BufDiagMessages())

  CleanupDiagServer()
enddef

# Up to the limit, the order from the server is kept for diagnostics at the
# same position.  Over it, that is the order for each severity.
def g:Test_MaxDiagnostics_Order()
  var lspserver = MakeDiagServer('XmaxDiagOrder.c', 4)
  var uri = util.LspBufnrToUri(bufnr())
  var diags = [MakeDiag(1, 4, 'hint'), MakeDiag(1, 2, 'warning 1'),
	       MakeDiag(1, 1, 'error'), MakeDiag(1, 2, 'warning 2')]
  diag.DiagNotification(lspserver, uri, diags->deepcopy(), 'push')
  assert_equal(['hint', 'warning 1', 'error', 'warning 2'], BufDiagMessages())

  diags->add(MakeDiag(1, 1, 'error 2'))
  diag.DiagNotification(lspserver, uri, diags, 'push')
  assert_equal(['error', 'error 2', 'warning 1', 'warning 2'],
	       BufDiagMessages())

  CleanupDiagServer()
enddef

# processDiagHandler gets all the diagnostics, with decoded positions, and the
# ones it removes don't count towards the limit.
def g:Test_MaxDiagnostics_AfterProcessDiagHandler()
  var seen: list<list<any>> = []
  var lspserver = MakeDiagServer('XmaxDiagHandler.c', 2, (diags) => {
    for d in diags
      seen->add([d.message, d.range.start.character, d.range.end.character])
    endfor
    return diags->filter((_, d) => d.message !~ 'silent')
  })
  lspserver.posEncoding = 16
  lspserver.needOffsetEncoding = true
  var uri = util.LspBufnrToUri(bufnr())
  # "𝔸" is two UTF-16 code units
  var diags = [MakeDiag(1, 1, 'silent 1', 2), MakeDiag(2, 1, 'silent 2', 3),
	       MakeDiag(3, 1, 'silent 3', 9), MakeDiag(4, 2, 'warning', 3),
	       MakeDiag(5, 1, 'error', 4)]
  var sent = diags->copy()
  diag.DiagNotification(lspserver, uri, diags, 'push')
  assert_equal([['silent 1', 1, 2], ['silent 2', 2, 3], ['silent 3', 8, 9],
		['warning', 2, 3], ['error', 3, 4]], seen)
  assert_equal(['warning', 'error'], BufDiagMessages())
  assert_equal([2, 3], diag.GetDiagsForBuf()
			  ->mapnew((_, d) => d.range.start.character))
  # The handler changed its own list
  assert_equal(sent, diags)

  CleanupDiagServer()
enddef

# Positions are decoded only for the diagnostics that are kept
def g:Test_MaxDiagnostics_DecodesKeptPositions()
  for [encoding, character] in [[8, 7], [16, 4]]
    var lspserver = MakeDiagServer('XmaxDiagDecode.c', 1)
    lspserver.posEncoding = encoding
    lspserver.needOffsetEncoding = true
    var uri = util.LspBufnrToUri(bufnr())
    var diags = [MakeDiag(1, 2, 'warning', character),
		 MakeDiag(2, 1, 'error', character)]
    diag.DiagNotification(lspserver, uri, diags, 'push')
    assert_equal(MakeDiag(2, 1, 'error', 3), diag.GetDiagsForBuf()[0])
    assert_equal(MakeDiag(1, 2, 'warning', character), diags[0])
    CleanupDiagServer()
  endfor
enddef

# Pushed and pulled diagnostics share the limit, whichever comes first
def g:Test_MaxDiagnostics_PushAndPull()
  var lspserver = MakeDiagServer('XmaxDiagPushPull.c', 3)
  var uri = util.LspBufnrToUri(bufnr())
  var hints = range(1, 5)->mapnew((_, n) => MakeDiag(n, 4, $'hint {n}'))
  var errors = [MakeDiag(6, 1, 'error 1'), MakeDiag(7, 1, 'error 2')]
  for [first, second] in [['push', 'pull'], ['pull', 'push']]
    diag.DiagNotification(lspserver, uri, hints->deepcopy(), first)
    diag.DiagNotification(lspserver, uri, errors->deepcopy(), second)
    assert_equal(['hint 1', 'error 1', 'error 2'], BufDiagMessages())
    assert_equal(['error 2'], diag.GetDiagsByLine(bufnr(), 7, lspserver)
				  ->mapnew((_, d) => d.message))

    # The hints come back when the errors are gone
    diag.DiagNotification(lspserver, uri, [], second)
    assert_equal(['hint 1', 'hint 2', 'hint 3'], BufDiagMessages())
    diag.DiagNotification(lspserver, uri, [], first)
    assert_equal([], BufDiagMessages())
  endfor

  # The limit is lowered below what is already there
  diag.DiagNotification(lspserver, uri, hints->deepcopy(), 'push')
  g:LspOptionsSet({maxDiagnostics: 1})
  diag.DiagNotification(lspserver, uri, errors->deepcopy(), 'pull')
  assert_equal(['error 1'], BufDiagMessages())

  CleanupDiagServer()
enddef

# Only here to because the test runner needs it
def g:StartLangServer(): bool
  return true
enddef

# vim: tabstop=8 shiftwidth=2 softtabstop=2 noexpandtab
