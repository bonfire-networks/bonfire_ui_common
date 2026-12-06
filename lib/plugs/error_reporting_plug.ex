defmodule Bonfire.UI.Common.ErrorReportingPlug do
  @behaviour Plug
  # import Untangle

  defmacro __using__(_) do
    quote do
      require Bonfire.Common.Extend
      Bonfire.Common.Extend.use_if_enabled(Sentry.PlugCapture)
    end
  end

  @impl true
  def init(_opts) do
    []
  end

  @impl true
  def call(conn, opts) do
    if Bonfire.Common.Errors.maybe_sentry_dsn(),
      # through `maybe_apply` because the `sentry` dep is not compiled in every env (eg. test)
      do:
        Bonfire.Common.Utils.maybe_apply(Sentry.PlugContext, :call, [conn, opts],
          fallback_return: conn
        ),
      else: conn
  end
end
