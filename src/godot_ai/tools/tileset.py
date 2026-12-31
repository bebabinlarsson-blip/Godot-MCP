"""MCP tool for TileSet management."""

from __future__ import annotations

from fastmcp import FastMCP

from godot_ai.handlers import tileset as tileset_handlers
from godot_ai.tools._meta_tool import register_manage_tool

_DESCRIPTION = """\
TileSet management — atlas inspection tools.

Ops:
  • tileset_diagnose(tileset_path, check_collision=False, physics_layer=0, max_findings=80)
        Read-only TileSet doctor: missing textures, atlas sizing, tiles outside
        textures, tile pixel-size inconsistencies, and optional missing collision.
        Collision checks are opt-in because decorative tiles need no shapes.
        Rotated tile variants are not errors by themselves.

  • tileset_get_atlas_tiles(tileset_path, source_id)
        Return all occupied atlas tile positions for one source in a TileSet.
        Read-only — does not modify any resource or project file.

        tileset_path: res:// path to the .tres TileSet resource (required)
        source_id:    raw TileSet source id of the TileSetAtlasSource to query (required, ≥ 0)

        Returns:
          {"tiles": [{"col": int, "row": int}, ...], "count": int}

        Error codes (passed through from GDScript handler):
          MISSING_REQUIRED_PARAM  — tileset_path empty or source_id absent
          RESOURCE_NOT_FOUND      — tileset_path does not exist on disk
          WRONG_TYPE              — not a TileSet, or source is not a TileSetAtlasSource
          VALUE_OUT_OF_RANGE      — source_id does not exist in this TileSet

  • tileset_get_atlas_image(tileset_path, source_id, max_size=0)
        Return the atlas sprite-sheet texture of a TileSetAtlasSource as a
        Base64-encoded PNG image.  Read-only — reads the texture directly
        from the resource without any UI interaction.

        tileset_path: res:// path to the .tres TileSet resource (required)
        source_id:    raw TileSet source id of the TileSetAtlasSource to query (required, ≥ 0)
        max_size:     optional int; if > 0, scale the image so its longest
                      edge is at most max_size pixels (default 0 = full res)

        Returns:
          {"image_base64": str, "width": int, "height": int,
           "original_width": int, "original_height": int, "format": "png"}

        Error codes (passed through from GDScript handler):
          MISSING_REQUIRED_PARAM  — tileset_path empty or source_id absent
          RESOURCE_NOT_FOUND      — tileset_path does not exist on disk
          WRONG_TYPE              — not a TileSet, source not a TileSetAtlasSource,
                                    or source has no texture assigned
          VALUE_OUT_OF_RANGE      — source_id does not exist in this TileSet

  • tileset_add_custom_data_layer(tileset_path, name, type)
        type: bool, int, float, string, vector2, vector2i or color.

  • tileset_set_tile_data(tileset_path, source_id, atlas_col=0, atlas_row=0,
        custom_data={}, terrain_set=None, terrain=None, peering_bits={})
        Set values on one tile. custom_data maps layer name to value. A
        terrain_set or terrain one past the last adds it. peering_bits maps
        right_side, bottom_side, top_left_corner, ... to a terrain id.
        Writes the file; not undoable. Collision polygons:
        tileset_create_collision_polygon.

  • tileset_get_tile_data(tileset_path, source_id, atlas_col=0, atlas_row=0)
        Read a tile's custom data, terrain and collision polygon counts.

  • Atlas image workflow:
        To visually inspect what tiles look like, use tileset_get_atlas_image
        instead of editor screenshots. It reads the texture directly from the
        resource — no UI interaction or editor state required.
"""


def register_tileset_tools(mcp: FastMCP) -> None:
    register_manage_tool(
        mcp,
        tool_name="tileset_manage",
        description=_DESCRIPTION,
        ops={
            "tileset_diagnose": tileset_handlers.tileset_diagnose,
            "tileset_get_atlas_tiles": tileset_handlers.tileset_get_atlas_tiles,
            "tileset_get_atlas_image": tileset_handlers.tileset_get_atlas_image,
            "tileset_create_from_texture": tileset_handlers.tileset_create_from_texture,
            "create_from_texture": tileset_handlers.tileset_create_from_texture,
            "tileset_create_collision_polygon": tileset_handlers.tileset_create_collision_polygon,
            "create_collision_polygon": tileset_handlers.tileset_create_collision_polygon,
            "tileset_scaffold_terrain_bitmasks": tileset_handlers.tileset_scaffold_terrain_bitmasks,
            "scaffold_terrain_bitmasks": tileset_handlers.tileset_scaffold_terrain_bitmasks,
            "tileset_add_custom_data_layer": tileset_handlers.tileset_add_custom_data_layer,
            "tileset_set_tile_data": tileset_handlers.tileset_set_tile_data,
            "tileset_get_tile_data": tileset_handlers.tileset_get_tile_data,
        },
        returns_image=True,
        read_resource_forms={
            "tileset_diagnose": None,
            "tileset_get_atlas_tiles": None,
            "tileset_get_atlas_image": None,
            "tileset_get_tile_data": None,
        },
    )
