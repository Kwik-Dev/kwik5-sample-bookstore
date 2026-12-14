application = {
	content =
	{
		fps = 60,
		-- the bookstore books are landscape: pages compose into 1920x1280 PSD
		-- pixels, i.e. 480x320 design space (scale 0.25 in the layer files)
		width = 480,
		height = 320,
		scale = "adaptive",
		-- scale = "letterbox",
		xAlign = "center",
		yAlign = "center",

		imageSuffix =
		{
			["@2x"] = 2.000,
			["@4x"] = 4.000
		},
    license =
    {
        google =
        {
            key = "Please set your google license key",
        },
    },
	},
 }