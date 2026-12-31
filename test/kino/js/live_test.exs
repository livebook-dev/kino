defmodule Kino.JS.LiveTest do
  use Kino.LivebookCase, async: true

  alias Kino.TestModules.LiveCounter

  # Integration tests covering callback paths
  describe "LiveCounter" do
    test "handle_connect/1" do
      kino = LiveCounter.new(0)
      LiveCounter.bump(kino, 1)
      count = connect(kino)
      assert count == 1
    end

    test "handle_cast/2 with event broadcast" do
      kino = LiveCounter.new(0)
      LiveCounter.bump(kino, 2)
      assert_broadcast_event(kino, "bump", %{by: 2})
    end

    test "handle_call/3" do
      kino = LiveCounter.new(0)
      LiveCounter.bump(kino, 1)
      count = LiveCounter.read(kino)
      assert count == 1
    end

    test "handle_call/3 :noreply" do
      kino = LiveCounter.new(0)
      LiveCounter.bump(kino, 1)
      count = LiveCounter.read_after(kino, 0)
      assert count == 1
    end

    test "handle_info/2" do
      kino = LiveCounter.new(0)
      send(kino.pid, {:ping, self()})
      assert_receive :pong
    end

    test "handle_event/3" do
      kino = LiveCounter.new(0)
      # Simulate a client event
      push_event(kino, "bump", %{"by" => 2})
      count = LiveCounter.read(kino)
      assert count == 2
    end

    test "handle_event/3 with send event" do
      kino = LiveCounter.new(0)
      # Simulate a client event
      _ = connect(kino)
      push_event(kino, "ping", %{})
      assert_send_event(kino, "pong", %{})
    end
  end

  test "connect reply and events have increasing sequence numbers" do
    %{ref: ref} = kino = LiveCounter.new(0)

    LiveCounter.bump(kino, 1)
    send(kino.pid, {:connect, self(), %{ref: ref, origin: inspect(self())}})
    LiveCounter.bump(kino, 1)
    push_event(kino, "ping", %{})

    assert_receive {:runtime_broadcast, "js_live", ^ref, {:event, "bump", _, %{seq: seq1}}}
    assert_receive {:connect_reply, 1, %{ref: ^ref, seq: seq2}}
    assert_receive {:runtime_broadcast, "js_live", ^ref, {:event, "bump", _, %{seq: seq3}}}
    assert_receive {:event, "pong", _, %{ref: ^ref, seq: seq4}}

    assert 0 < seq1
    assert seq1 < seq2
    assert seq2 < seq3
    assert seq3 < seq4

    # The client is written in JavaScript, so the numbers must be safe integers
    assert seq4 < 2 ** 53
  end

  test "server ping" do
    %{ref: ref} = kino = LiveCounter.new(0)
    send(kino.pid, {:ping, self(), :metadata, %{ref: ref}})
    assert_receive {:pong, :metadata, %{ref: ^ref}}
  end

  test "monitor/1" do
    %{pid: pid} = kino = LiveCounter.new(0)
    ref = Kino.JS.Live.monitor(kino)
    assert is_reference(ref)
    Process.exit(pid, :kill)
    assert_receive {:DOWN, ^ref, :process, ^pid, :killed}
  end

  test "export" do
    %{ref: ref} = kino = LiveCounter.new(0)
    send(kino.pid, {:export, self(), %{ref: ref}})
    assert_receive {:export_reply, {"text", 0}, %{ref: ^ref}}
  end
end
