defmodule Bonfire.UI.Common.QRCodeLiveTest do
  @moduledoc "The \"QR code\" item for a link, the window it opens, and the signed address its image comes from."
  use Bonfire.UI.Common.ConnCase, async: true
  use Repatch.ExUnit

  alias Bonfire.UI.Common.QRCodeController
  alias Bonfire.UI.Common.QRLinkLive

  @link "https://example.local/post/1"

  # what a visitor gets when there is no `user`: nobody in the context
  defp item(props, user \\ nil) do
    context = if user, do: [current_user: user, current_user_id: user.id], else: []

    render_stateless(QRLinkLive, [id: "qr", url: @link] ++ props, context)
    |> Floki.parse_fragment!()
  end

  describe "the image" do
    test "is an SVG at the signed address, which only the browser may keep" do
      conn = get(build_conn(), QRCodeController.path(@link))

      assert conn.status == 200
      assert conn |> get_resp_header("content-type") |> hd() =~ "image/svg+xml"
      assert conn.resp_body =~ "<svg"
      assert conn |> get_resp_header("cache-control") |> hd() =~ "private"
    end

    test "is large by itself, for when it is downloaded" do
      assert get(build_conn(), QRCodeController.path(@link)).resp_body =~
               ~s(width="1024" height="1024")
    end

    test "has the icon it was signed with in the middle" do
      plain = get(build_conn(), QRCodeController.path(@link)).resp_body
      user = get(build_conn(), QRCodeController.path(@link, "ph:user-fill")).resp_body
      group = get(build_conn(), QRCodeController.path(@link, "ph:users-three-fill")).resp_body

      refute plain =~ "currentColor"
      assert user =~ "currentColor"
      assert group =~ "currentColor"
      assert user != group
    end

    test "is a code without an icon when there is no such icon" do
      conn = get(build_conn(), QRCodeController.path(@link, "ph:no-such-icon"))

      assert conn.status == 200
      assert conn.resp_body == get(build_conn(), QRCodeController.path(@link)).resp_body
    end

    test "is refused when the signature or the link is changed" do
      path = QRCodeController.path(@link)
      ["", "qr", link, sig] = String.split(path, "/")
      other = Base.url_encode64("https://example.local/other", padding: false)

      assert get(build_conn(), "/qr/#{link}/x#{sig}").status == 404
      assert get(build_conn(), "/qr/#{other}/#{sig}").status == 404
      assert get(build_conn(), "/qr/not*base64/#{sig}").status == 404
      # control: the address as signed still answers
      assert get(build_conn(), path).status == 200
    end
  end

  describe "the item for a visitor" do
    test "has its window in the page, with the image loaded only when it shows" do
      html = item(kind: :share)

      assert [img] = Floki.find(html, "dialog [data-role=qr_code] img")
      assert Floki.attribute(img, "loading") == ["lazy"]
      assert Floki.attribute(img, "src") == [QRCodeController.path(@link)]
      # the link is in the image's description, not shown as text
      assert Floki.attribute(img, "alt") == ["QR code of #{@link}"]
      refute html |> Floki.find("dialog [data-role=qr_code]") |> Floki.text() =~ @link
    end

    test "has a link that downloads the image it shows" do
      window = item(icon: "ph:user-fill") |> Floki.find("[data-role=qr_code]")

      assert [link] = Floki.find(window, "a[data-role=qr_download]")
      assert Floki.attribute(link, "download") == ["qr-code.svg"]
      assert Floki.attribute(link, "href") == Floki.attribute(window, "img", "src")
    end

    test "asks for the image with its icon" do
      img = item(icon: "ph:user-fill") |> Floki.find("[data-role=qr_code] img")
      assert Floki.attribute(img, "src") == [QRCodeController.path(@link, "ph:user-fill")]
    end

    test "says whether it shares or invites" do
      share = item(kind: :share) |> Floki.text()
      assert share =~ "Share QR code"
      assert share =~ "Scan to open this page"

      invite = item(kind: :invite) |> Floki.text()
      assert invite =~ "Invite with QR code"
      assert invite =~ "Scan to join"
      refute invite =~ "Scan to open this page"
    end

    test "says that the link does not let anyone join, only for something closed" do
      assert item(kind: :share, closed: true) |> Floki.text() =~ "This only opens the page"

      open = item(kind: :share) |> Floki.text()
      assert open =~ "Scan to open this page"
      refute open =~ "This only opens the page"
    end

    test "makes a path into a full address" do
      full = Bonfire.Common.URIs.base_url() <> "/&some-group"

      assert item(url: "/&some-group") |> Floki.attribute("[data-role=qr_code] img", "src") ==
               [QRCodeController.path(full)]
    end
  end

  test "the item for someone signed in is only a button, with no window or image in the page" do
    html = item([kind: :share], fake_user!(fake_account!()))

    assert [_] = Floki.find(html, "button[data-role=qr_link]")
    assert Floki.find(html, "img") == []
    assert Floki.find(html, "dialog") == []
  end

  test "there is no item when codes can't be made, as `eqrcode` is optional" do
    assert item(url: @link) |> Floki.find("[data-role=qr_link]") != []

    Repatch.patch(Bonfire.Common.QRCode, :available?, fn -> false end)
    assert item(url: @link) |> Floki.find("[data-role=qr_link]") == []
  end

  test "there is no item without a link" do
    assert item(url: @link) |> Floki.find("[data-role=qr_link]") != []
    assert item(url: nil) |> Floki.find("[data-role=qr_link]") == []
  end
end
