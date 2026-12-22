--- Rendering: HDR, scanout, scheduling and the cursor.

hl.config({
  render = {
    direct_scanout = 2,
    new_render_scheduling = true,
    use_fp16 = 1,
    cm_auto_hdr = true,
    send_content_type = true,
    cm_enabled = true,
  },
  quirks = {
    prefer_hdr = 2,
  },
  cursor = {
    no_hardware_cursors = 0,
  },
})
