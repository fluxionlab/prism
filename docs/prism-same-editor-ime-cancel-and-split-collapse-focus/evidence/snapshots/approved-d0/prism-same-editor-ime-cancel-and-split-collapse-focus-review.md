# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| N-01 | d0 | note | D-03 SplitPane::apply_geometry 阶段 1 | 建议在阶段 1 完成 false->true 后同步刷新 pane_{a,b}_visible 至 (prev_a\|\|next_a, prev_b\|\|next_b)，再于阶段 3 更新为 (next_a, next_b)，防止 on_change 重入读到旧快照（不阻塞） | note | |
| N-02 | d0 | note | D-02 Windows WM_IME_ENDCOMPOSITION / win_sync_ime_context | 建议在 WM_IME_ENDCOMPOSITION 与 win_sync_ime_context 的 !has_focused_editor 路径一并清零 host->ime_marked_active，与 host->ime_composing 保持对称（不阻塞） | note | |
| N-03 | d0 | note | D-04 @app.split_pane 初始挂载顺序 | 建议在调用 build_a(a_ctx)/build_b(b_ctx) 之前先对 pane_{a,b} 焦点组执行 set_scene_node 与初始 set_visible，确保初始折叠或 second_visible=false 时子构建器内 focused=true 被立即拒焦（不阻塞） | note | |
