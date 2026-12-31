"""MCP tool for AudioStreamPlayer — sound effects, music, ambience.

Godot ships three AudioStreamPlayer flavors, all covered here:

- ``AudioStreamPlayer`` (``type="1d"``) — non-spatial (UI clicks, music, 2D
  ambient). Plays at a fixed volume regardless of listener position.
- ``AudioStreamPlayer2D`` (``type="2d"``) — 2D spatial attenuation from a
  node position in a 2D scene.
- ``AudioStreamPlayer3D`` (``type="3d"``) — 3D spatial with attenuation,
  doppler, area reverb.

Streams are loaded from already-imported ``res://`` paths.
"""

from __future__ import annotations

from fastmcp import FastMCP

from godot_ai.handlers import audio as audio_handlers
from godot_ai.tools._meta_tool import register_manage_tool

_DESCRIPTION = """\
Sound effects, music, ambience (AudioStreamPlayer / 2D / 3D).

Ops:
  • player_create(parent_path, name="AudioStreamPlayer", type="1d")
        Create an AudioStreamPlayer / 2D / 3D node. type: "1d" | "2d" | "3d".
  • player_set_stream(player_path, stream_path)
        Assign an AudioStream resource (.ogg/.wav/.mp3 or .tres). Returns
        duration_seconds.
  • player_set_playback(player_path, volume_db?, pitch_scale?, autoplay?, bus?)
        Update common playback properties atomically. Pass only fields to
        change; at least one of volume_db/pitch_scale/autoplay/bus required.
  • play(player_path, from_position=0.0)
        Start real editor preview playback. Not undoable.
  • stop(player_path)
        Stop editor preview playback. Not undoable.
  • list(root="res://", include_duration=True)
        Scan project for AudioStream resources (every subclass + .tres/.res).
  • generate_procedural_sfx(preset="jump", dest_path="", duration=0.0, sample_rate=22050)
        Synthesize a chiptune PCM .wav sound effect directly into res://.
        Presets: jump | coin | laser | hit | explosion | powerup | step | click.
        For live synthesis with AudioStreamGenerator instead: on web exports
        set the player's playback_type to 1 (STREAM), or nothing is heard.
  • scaffold_buses(volumes=None)
        Configure standard Master, Music, SFX, and UI audio buses in AudioServer.
  • scaffold_music_player(parent_path="", name="MusicPlayer", stream_path="",
                          autoplay=True, volume_db=0.0, bus="Music", loop=True)
        Scaffold a dedicated background music player (AudioStreamPlayer)
        routed to the Music bus with autoplay and loop configuration.
  • scaffold_sound_manager(name="SoundManager", script_path="res://scripts/sound_manager.gd",
                           pool_size=16, bus="SFX", register_autoload=True)
        Scaffold a multi-channel sound effect manager singleton with AudioStreamPlayer
        pooling, pitch variation, and 2D spatial audio helper.
  • bus_list()
        List all AudioServer buses with their properties and effects.
  • bus_add(name, send="Master", volume_db=0.0, at_pos=-1)
        Add a new audio bus and route it to a parent bus.
  • bus_remove(bus)
        Remove an audio bus by name or index.
  • bus_set_properties(bus, volume_db?, send?, solo?, mute?, bypass_effects?)
        Update properties on an existing bus.
  • bus_add_effect(bus="Master", effect_type="reverb", params={}, at_pos=-1)
        Add an audio effect to a bus. Types: Reverb, Delay, Chorus, Phaser,
        Distortion, EQ, Compressor, Limiter, LowPassFilter, HighPassFilter,
        BandPassFilter, NotchFilter, Amplify.
  • bus_save_layout(path="res://default_bus_layout.tres")
        Save the current AudioServer bus layout to a resource file.
"""


def register_audio_tools(mcp: FastMCP) -> None:
    register_manage_tool(
        mcp,
        tool_name="audio_manage",
        description=_DESCRIPTION,
        ops={
            "player_create": audio_handlers.audio_player_create,
            "player_set_stream": audio_handlers.audio_player_set_stream,
            "player_set_playback": audio_handlers.audio_player_set_playback,
            "play": audio_handlers.audio_play,
            "stop": audio_handlers.audio_stop,
            "list": audio_handlers.audio_list,
            "generate_procedural_sfx": audio_handlers.audio_generate_procedural_sfx,
            "scaffold_buses": audio_handlers.audio_scaffold_buses,
            "scaffold_music_player": audio_handlers.audio_scaffold_music_player,
            "scaffold_sound_manager": audio_handlers.audio_scaffold_sound_manager,
            "bus_list": audio_handlers.audio_bus_list,
            "bus_add": audio_handlers.audio_bus_add,
            "bus_remove": audio_handlers.audio_bus_remove,
            "bus_set_properties": audio_handlers.audio_bus_set_properties,
            "bus_add_effect": audio_handlers.audio_bus_add_effect,
            "bus_save_layout": audio_handlers.audio_bus_save_layout,
        },
        read_resource_forms={
            ## Audio reads are stateful and per-player; no aggregate resource.
            "play": None,
            "stop": None,
            "list": None,
            "bus_list": None,
        },
    )
