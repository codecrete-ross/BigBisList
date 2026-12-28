-- Synthetic identity transitions with the fixed 52729d5a destination.
-- Exercise the compatibility policy without equating a newly generated
-- catalog to the old one. Actual previous writers run in separate processes.
local data = BigBiSListData
local source = "a7af5ca2782249929ca2758442741fbf25ba97e75e276023a8cbd1fd1527111d"
data.runtime_indexes.guide_signature, data.guide_index.signature = source, source
data.guide_index.generation = "29d5b144edf6b4fdb331a43ddf7676c914d11c279fc3a40653ee9a8d06a8cab1"
data.published_gear.signature = "2855d5a6c399e1d9198193f872e88636ab029cee20bca7f27731275d920cff2d"
data.published_gear.comparison_signature = "52db78698cb63a714074ae9f55bc9ddf6629bac880c8bb93860c6ddb8ed418e2"
