










-- Native API
local id = MiniNotify.add({
  { { 'Multi', 'String' }, { 'color' } },
  { { 'and', 'Bold' } },
  { { 'multi' }, { 'line', 'String' }, { ' messages' } },
})
vim.defer_fn(function() MiniNotify.remove(id) end, 3000)

-- `vim.notify`
vim.notify('Error #1', vim.log.levels.ERROR)
vim.notify('Warning #1', vim.log.levels.WARN)
vim.notify('Info #1', vim.log.levels.INFO)
vim.notify('Error #2', vim.log.levels.ERROR)

-- LSP and Nvim progress updates
_G.mock_progress_updates = function()
  -- Helpers
  local mock_attach_lsp = function()
    if _G.lsp_client_id ~= nil then return end

    local requests = {
      initialize = function(_) return { capabilities = {} } end,
      shutdown = function(_) return nil end,
    }

    local cmd = function()
      local is_closing, request_id = false, 0
      return {
        request = function(method, params, callback)
          local method_impl = requests[method]
          if method_impl ~= nil then callback(nil, method_impl(params)) end
          request_id = request_id + 1
          return true, request_id
        end,
        notify = function(_, _) return false end,
        is_closing = function() return is_closing end,
        terminate = function() is_closing = true end,
      }
    end

    -- Start server and attach to current buffer
    _G.lsp_client_id = vim.lsp.start({ name = 'mock-lsp', cmd = cmd, root_dir = vim.fn.getcwd() })
  end
  local defer_call_lsp_handler = function(token, value, delay)
    vim.defer_fn(function()
      local ctx = { bufnr = vim.api.nvim_get_current_buf(), client_id = _G.lsp_client_id }
      local result = { token = token, value = value }
      vim.lsp.handlers['$/progress'](nil, result, ctx, {})
    end, delay)
  end
  local make_msg = function(prefix, step, n_steps)
    return prefix == '' and '' or string.format('%s %d/%d', prefix, step, n_steps)
  end
  local schedule_lsp = function(token, times, title, prefix)
    local n = #times - 1
    local init_value = { kind = 'begin', title = title, message = make_msg(prefix, 0, n), percentage = 0 }
    defer_call_lsp_handler(token, init_value, times[1])

    for j = 1, n do
      local percent = math.floor(100 * j / n)
      local value = { kind = 'report', title = title, message = make_msg(prefix, j, n), percentage = percent }
      defer_call_lsp_handler(token, value, times[j + 1])
    end

    local value = { kind = 'end', title = title, message = nil, percentage = 100 }
    defer_call_lsp_handler(token, value, times[#times])
  end

  local schedule_nvim = function(times, title, prefix, final_status)
    local n = #times - 1
    local opts = { kind = 'progress', source = 'mock-nvim', status = 'running', title = title, percent = 0 }
    vim.defer_fn(function() opts.id = vim.api.nvim_echo({ { make_msg(prefix, 0, n) } }, false, opts) end, times[1])

    for j = 1, n do
      vim.defer_fn(function()
        opts.percent = math.floor(100 * j / n)
        vim.api.nvim_echo({ { make_msg(prefix, j, n) } }, false, opts)
      end, times[j + 1])
    end

    vim.defer_fn(function()
      opts.status = final_status
      opts.percent = 100
      vim.api.nvim_echo({ { '' } }, false, opts)
    end, times[#times])
  end

  -- Compute random times
  math.randomseed(42)
  local n_lsp, n_nvim = 3, 3
  local n = n_lsp + n_nvim

  local progress_times = {}
  for i = 1, n do
    local start, duration = math.random(2000), math.random(4000, 6000)
    local update_times = { start }
    for j = 1, math.random(2, 50) do
      update_times[j + 1] = start + math.random(duration)
    end
    table.sort(update_times)
    progress_times[i] = update_times
  end
  table.sort(progress_times, function(a, b) return a[1] < b[1] end)

  -- Schedule LSP
  mock_attach_lsp()
  schedule_lsp('demo1', progress_times[1], 'Working', '')
  schedule_lsp('demo2', progress_times[2], 'Loading', 'file')
  schedule_lsp('demo3', progress_times[3], 'Linting', '')

  -- Schedule Nvim
  schedule_nvim(progress_times[4], 'Thinking', '', 'success')
  schedule_nvim(progress_times[5], 'Doing', 'job', 'cancel')
  schedule_nvim(progress_times[6], 'Mocking', 'step', 'failed')
end
