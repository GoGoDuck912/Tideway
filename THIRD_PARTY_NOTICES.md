# Credits and licences

Tideway is an independent game set on Sydney Harbour, created by [Peike Li](https://github.com/GoGoDuck912) with AI assistance in programming, artwork and testing.

The original code is © 2026 Peike Li, distributed under the [MIT licence](LICENSE). Keep the notice with copies or substantial portions of the code. The licence for the code does not grant rights to third-party works, marks, models, recordings or geographic data. The artwork in screenshots and the separate Harbour pack includes material from the sources below.

## Engine

The macOS app includes [Godot Engine 4.5.1](https://github.com/godotengine/godot/releases/tag/4.5.1-stable). See the [Godot licence](licenses/Godot-license.txt) and [engine dependency notices](licenses/Godot-third-party.txt).

## Map and elevation

- © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). The map and OSM-derived geographic databases are available under the [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1-0/). Tideway projects and clips features from the [BBBike Sydney extract](https://download.bbbike.org/osm/bbbike/Sydney/), repairs water polygons and uses shorelines, wharves, vegetation, roads, buildings and labels to place game objects. The Harbour pack includes the machine-readable derivative database and its schema under `Harbour/Geography/`.
- © Department Customer Service. The [NSW Spatial Services 5 m DEM, Sydney 9130](https://portal.spatial.nsw.gov.au/portal/home/item.html?id=437c0697e6524d8ebf10ad0d915bc219), extracted 16 December 2026 in NSW, is used under [CC BY 3.0 Australia](https://creativecommons.org/licenses/by/3.0/au/). Elevations are reprojected, resampled, adjusted near the waterline and blended with other terrain.
- © State of New South Wales, Department of Customer Service. [NSW Imagery](https://maps.six.nsw.gov.au/arcgis/rest/services/public/NSW_Imagery/MapServer) and [NSW Cadastre](https://maps.six.nsw.gov.au/arcgis/rest/services/public/NSW_Cadastre/MapServer/9) informed exterior shapes, lot boundaries and plantings. The game uses rendered geometry. The pack excludes aerial photographs and parcel records.
- Microsoft [Global ML Building Footprints](https://github.com/microsoft/GlobalMLBuildingFootprints), [CDLA Permissive 2.0](licenses/CDLA-Permissive-2.0.txt). Footprints and partial height estimates are filtered and deduplicated for the building generator.
- SRTM and GMTED2010 data courtesy of the U.S. Geological Survey via [Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) and [Tilezen](https://github.com/tilezen/joerd/blob/master/docs/attribution.md). Elevation samples are smoothed and blended into the shore. USGS has not verified the reconstruction.
- [Copernicus DEM GLO-30](https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM) supplies resampled heights for the distant landscape.

> produced using Copernicus WorldDEM-30 © DLR e.V. 2010-2014 and © Airbus Defence and Space GmbH 2014-2018 provided under COPERNICUS by the European Union and ESA; all rights reserved.

## Water and vegetation

- Wilson, Kaya Max and Power, Hannah E (2018). [Seamless bathymetry and topography dataset for Sydney Harbour (Port Jackson) at 10m gridsize](https://doi.org/10.1594/PANGAEA.885014). School of Environmental and Life Sciences, The University of Newcastle, Australia. PANGAEA. [CC BY 3.0](https://creativecommons.org/licenses/by/3.0/). Depths are reprojected, interpolated and offset to drive water colour and currents.
- © State of New South Wales through NSW Department of Primary Industries, Fisheries. [Estuarine Macrophytes](https://spatial.industry.nsw.gov.au/arcgis/rest/services/Fisheries_Portal/Estuarine_Macrophytes/MapServer/0), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Historic Port Jackson seagrass records are filtered and rasterised for seabed shading.
- [High Resolution Canopy Height Maps V2](https://registry.opendata.aws/dataforgood-fb-forestsv2/) by WRI and Meta, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Tree placement, height and wind shelter are estimated from projected and filtered canopy maps.
- Contains modified Copernicus Sentinel data 2025 and 2026. [Sentinel-2 L2A COGs](https://registry.opendata.aws/sentinel-2-l2a-cogs/) provide resampled bands for vegetation indices and colour.

## Models and artwork

- [Sydney Opera House](https://sketchfab.com/3d-models/sydney-opera-house-317b2d540f0a4f7e8d87dd3b0372712d) by Nick Reinhardt, accessed via [Objaverse](https://huggingface.co/datasets/allenai/objaverse) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). The game adapts the mesh, materials, scale and placement.
- [MakeHuman Community](https://static.makehumancommunity.org/assets/assetpacks.html) and [MPFB](https://static.makehumancommunity.org/mpfb/faq/build_other_chargen.html) provide CC0 human meshes, morphs, rig weights and clothing bases. The rider and pedestrians are posed, shaded and adapted for play.
- The rider is fictional. Her portrait texture, selected posters and interiors incorporate generated artwork. The craft, sports equipment and harbour signs are game interpretations. All trademarks and trade names belong to their respective owners. No affiliation or endorsement is implied.

The game runs offline. Courses, depth, vessel movements and landmarks are approximate. Never use Tideway for navigation.

## Surfaces and skies

Surface maps are resized, tiled, recoloured and repacked. The game uses HDR skies for light and reflections, renders tree models from several angles and simplifies rock geometry.

[ambientCG](https://docs.ambientcg.com/license/) under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) provides [Facade006](https://ambientcg.com/view?id=Facade006), [Facade018A](https://ambientcg.com/view?id=Facade018A), [Facade019A](https://ambientcg.com/view?id=Facade019A), [Facade021B](https://ambientcg.com/view?id=Facade021B), [Facade023B](https://ambientcg.com/view?id=Facade023B), [Foam001](https://ambientcg.com/view?id=Foam001).

[Poly Haven](https://polyhaven.com/license) assets are available under CC0 1.0.

- [Aerial Grass Rock](https://polyhaven.com/a/aerial_grass_rock)
- [Asphalt 02](https://polyhaven.com/a/asphalt_02) by Rob Tuytel
- [Coast Land Rocks 02](https://polyhaven.com/a/coast_land_rocks_02)
- [Coast Sand Rocks 02](https://polyhaven.com/a/coast_sand_rocks_02)
- [Comfy Café](https://polyhaven.com/a/comfy_cafe) by Sergej Majboroda
- [Concrete Layers](https://polyhaven.com/a/concrete_layers)
- [Concrete Moss](https://polyhaven.com/a/concrete_moss) by Rob Tuytel
- [Concrete Wall 009](https://polyhaven.com/a/concrete_wall_009)
- [Dirty Concrete](https://polyhaven.com/a/dirty_concrete)
- [Granite Wall](https://polyhaven.com/a/granite_wall)
- [Herringbone Brick 03](https://polyhaven.com/a/herringbone_brick_03) by Charlotte Baglioni
- [Hilly Terrain 01 (Pure Sky)](https://polyhaven.com/a/hilly_terrain_01_puresky) by Jarod Guest & Sergej Majboroda
- [Hotel Room](https://polyhaven.com/a/hotel_room) by Greg Zaal
- [Industrial Sunset (Pure Sky)](https://polyhaven.com/a/industrial_sunset_puresky)
- [Island Tree 01](https://polyhaven.com/a/island_tree_01)
- [Island Tree 03](https://polyhaven.com/a/island_tree_03)
- [Jacaranda Tree](https://polyhaven.com/a/jacaranda_tree)
- [Kiara Interior](https://polyhaven.com/a/kiara_interior) by Greg Zaal
- [Kloofendal 48d Partly Cloudy (Pure Sky)](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) by Greg Zaal & Jarod Guest
- [Kloppenheim 06 (Pure Sky)](https://polyhaven.com/a/kloppenheim_06_puresky) by Greg Zaal & Jarod Guest
- [Kloppenheim 07 (Pure Sky)](https://polyhaven.com/a/kloppenheim_07_puresky)
- [Lebombo](https://polyhaven.com/a/lebombo) by Greg Zaal
- [Metal Plate 02](https://polyhaven.com/a/metal_plate_02)
- [Mossy Sandstone](https://polyhaven.com/a/mossy_sandstone) by Dimitrios Savva
- [Old Sandstone 02](https://polyhaven.com/a/old_sandstone_02) by Dimitrios Savva
- [Overcast Soil (Pure Sky)](https://polyhaven.com/a/overcast_soil_puresky)
- [Pine Tree 01](https://polyhaven.com/a/pine_tree_01)
- [Poly Haven Studio](https://polyhaven.com/a/poly_haven_studio) by Greg Zaal
- [Red Brick 03](https://polyhaven.com/a/red_brick_03)
- [Red Sandstone Tiles](https://polyhaven.com/a/red_sandstone_tiles)
- [Relax Inn Seaview Suite](https://polyhaven.com/a/relax_inn_seaview_suite) by Dario Barresi & Jenelle van Heerden
- [Rock Face 03](https://polyhaven.com/a/rock_face_03)
- [Rock Pitted Mossy](https://polyhaven.com/a/rock_pitted_mossy) by Dimitrios Savva & Rico Cilliers
- [Roof Tiles](https://polyhaven.com/a/roof_tiles)
- [Rough Linen](https://polyhaven.com/a/rough_linen)
- [Rusty Painted Metal](https://polyhaven.com/a/rusty_painted_metal)
- [Sandstone Blocks 04](https://polyhaven.com/a/sandstone_blocks_04)
- [Seaworn Sandstone Brick](https://polyhaven.com/a/seaworn_sandstone_brick) by Dimitrios Savva
- [St Blaize Cafe 01](https://polyhaven.com/a/st_blaize_cafe_01) by Jenelle van Heerden
- [Sunflowers (Pure Sky)](https://polyhaven.com/a/sunflowers_puresky) by Jarod Guest & Sergej Majboroda
- [Table Mountain 1 (Pure Sky)](https://polyhaven.com/a/table_mountain_1_puresky) by Greg Zaal & Jarod Guest
- [Table Mountain 2 (Pure Sky)](https://polyhaven.com/a/table_mountain_2_puresky) by Greg Zaal & Jarod Guest
- [Tree Small 02](https://polyhaven.com/a/tree_small_02)
- [Warm Restaurant](https://polyhaven.com/a/warm_restaurant) by Greg Zaal & Jarod Guest
- [White Plaster 02](https://polyhaven.com/a/white_plaster_02)
- [Witsand Private Harbor](https://polyhaven.com/a/witsand_private_harbor)
- [Wood Planks Grey](https://polyhaven.com/a/wood_planks_grey) by Rob Tuytel

## Sound

The original music uses samples from Versilian Studios' [VSCO 2 Community Edition](https://versilian-studios.com/vsco-community/) ([CC0 sample library](https://github.com/sgossner/VSCO-2-CE/tree/440300901dfe9275fd84e0b7763af1f8443ae62e)). The game combines synthesised boat and weather sounds with edited field recordings. The following Freesound contributors released their recordings under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

- [Sailboat-Water_rushing_by_leeward-Force_3.wav](https://freesound.org/people/4billboards/sounds/512127/) by 4billboards
- [Water_Lapping_Windy_Day_Gore_Creek_2.wav](https://freesound.org/people/DangerLaef/sounds/692542/) by DangerLaef
- [Sailing boat, bow wave (close perspective)](https://freesound.org/people/Pfannkuchn/sounds/360631/) by Pfannkuchn
- [Water sounds in small harbour.wav](https://freesound.org/people/Rimmer/sounds/648339/) by Rimmer
- [130723_Brela_HarborJump_F_4824.wav](https://freesound.org/people/blaukreuz/sounds/195877/) by blaukreuz
- [boat knocks fiberglass water laps on hull.flac](https://freesound.org/people/kyles/sounds/637206/) by kyles
- [WavesOnTheShore.wav](https://freesound.org/people/richardemoore/sounds/260263/) by richardemoore
- [JJMFX Underneath Sydney harbour bridge (boat horn, train overhead, industrial, light breeze).WAV](https://freesound.org/people/snapant/sounds/266339/) by snapant
- [Ferry Wharf.aif](https://freesound.org/people/thefilmbakery/sounds/137721/) by thefilmbakery
- [Jetski.wav](https://freesound.org/people/wjauch/sounds/212441/) by wjauch
