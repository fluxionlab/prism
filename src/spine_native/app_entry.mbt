///|
/// Replaceable custom application business root mounted by
/// `prism_window_create_app` and `prism_window_create(PRISM_APP_KIND_CUSTOM, ...)`.
///
/// To build a custom Prism desktop application without modifying internal
/// framework files or native platform hosts, replace the body of
/// `custom_app_root` with any Run-Once `(ctx : @app.ViewCtx) -> Unit` root
/// component and rebuild the single native archive:
///
///   `moon build --target native --release --output-json ./src/spine_native`
fn custom_app_root(ctx : @app.ViewCtx) -> Unit {
  @app.workspace_app_root(ctx)
}
