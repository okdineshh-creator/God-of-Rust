--!strict
-- Original outlines in a 1000-unit em. The R has a descending leg and
-- a counter cut through the shoulder. Two opposed chisel cuts form the T.
local paths = {
    {12,19, 145,19, 180,24, 204,35, 224,54, 235,77, 236,105, 228,130, 206,153, 171,168,
        219,243, 242,276, 268,303, 310,332, 270,324, 237,311, 209,294, 189,274, 170,246,
        131,178, 94,178, 94,267, 99,281, 130,290, 130,294, 9,294, 9,290, 36,281, 41,268,
        41,46, 36,32, 12,23},
    {94,34, 94,164, 127,164, 150,159, 169,146, 179,126, 181,95, 177,69, 167,51, 152,40, 130,34},
    {259,19, 378,19, 378,23, 350,32, 346,48, 346,199, 349,230, 357,250, 374,268, 395,277, 424,279,
        448,273, 468,258, 482,235, 487,202, 487,50, 482,33, 452,23, 452,19, 543,19, 543,23,
        516,33, 511,51, 511,202, 506,235, 494,259, 475,278, 448,292, 410,299, 370,296, 338,286, 314,268,
        300,244, 293,210, 293,46, 288,33, 259,23},
    {733,12, 731,92, 726,92, 715,62, 701,44, 681,32, 653,29, 629,34, 611,49, 606,67,
        611,84, 626,100, 650,114, 696,137, 722,155, 739,174, 749,197, 751,225, 744,248, 730,269,
        706,287, 683,295, 650,299, 615,295, 580,285, 566,299, 562,299, 561,206, 566,206, 578,237,
        591,257, 612,273, 635,282, 661,282, 685,275, 701,260, 707,241, 704,223, 692,207,
        668,191, 622,168, 593,150, 573,126, 565,104, 565,79, 574,56, 591,36, 614,23, 643,15,
        675,14, 715,24, 728,12},
    {774,4, 791,19, 970,19, 989,4, 994,88, 989,88, 972,54, 955,40, 908,37, 908,266, 914,281, 944,290,
        944,294, 817,294, 817,290, 847,281, 854,266, 854,37, 808,40, 791,53, 773,88, 768,88},
}
local size=Vector2.new(1000,340)
local function engrave(image: EditableImage)
    local pixels=buffer.create(1000*340*4)
    local random=Random.new(1906)
    local edges: {number}={}
    for y=0,339 do
        table.clear(edges)
        for _,path in paths do
            local a,b=path[#path-1],path[#path]
            for i=1,#path,2 do
                local x,h=path[i],path[i+1]
                if (b>y)~=(h>y) then table.insert(edges,math.round(a+(x-a)*(y-b)/(h-b))) end
                a,b=x,h
            end
        end
        table.sort(edges)
        for i=1,#edges,2 do
            local l,r=edges[i],edges[i+1]
            for x=l,r-1 do
                local grain=random:NextNumber()
                local oxidation=math.noise(x*.037,y*.034,3.71)*.33+math.noise(x*.18,y*.18,1.7)*.13
                local chip=math.max(0,.13-grain)*3.8
                local bevel=if x-l<3 then .26 elseif r-x<5 then -.35 else 0
                local tone=math.clamp(.92+oxidation+bevel+grain*.14-chip-.35*(y/340)^2,0,1.07)
                local warmth=math.clamp((y-120)/210-oxidation,0,1)
                local o=(1000*y+x)*4
                buffer.writeu8(pixels,o,math.min(255,250*tone))
                buffer.writeu8(pixels,o+1,(231-78*warmth)*tone)
                buffer.writeu8(pixels,o+2,(201-116*warmth)*tone)
                buffer.writeu8(pixels,o+3,if grain<.014 then 42 else 255)
            end
        end
        if y%48==47 then task.wait() end
    end
    image:WritePixelsBuffer(Vector2.zero,size,pixels)
end
return function(parent: Frame)
    local fallback=Instance.new("TextLabel")
    fallback.Name,fallback.Text,fallback.TextScaled="RUST","RUST",true
    fallback.BackgroundTransparency,fallback.Font,fallback.TextColor3=1,Enum.Font.Garamond,Color3.fromRGB(229,200,163)
    fallback.Size,fallback.Position=UDim2.fromOffset(480,163),UDim2.fromOffset(10,58)
    fallback.Parent=parent
    task.spawn(function()
        local ok,img=pcall(function()
            local image=game:GetService("AssetService"):CreateEditableImage({Size=size})
            assert(image)
            engrave(image)
            return image
        end)
        if not ok then return end
        if not parent.Parent then
            img:Destroy()
            return
        end
        local mark=Instance.new("ImageLabel")
        mark.Name,mark.BackgroundTransparency,mark.ImageContent="Rust",1,Content.fromObject(img)
        mark.Size,mark.Position,mark.Parent=fallback.Size,fallback.Position,parent
        fallback:Destroy()
        mark.Destroying:Once(function() img:Destroy() end)
    end)
end
