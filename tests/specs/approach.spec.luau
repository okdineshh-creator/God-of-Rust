--!nocheck
return function(T,load)
    local road=load("Road")
    T.test("Grell waits beyond the entrance and reacts to both flanks",function()
        T.eq(road.guardNear(0,3.5,24,0,-12),false)
        T.eq(road.guardNear(0,3.85,11,0,-12),true)
        T.eq(road.guardNear(0,3.85,11.1,0,-12),false)
        for _,x in {-22,22} do T.eq(road.guardNear(x,4,-12,0,-12),true) end
        T.eq(road.guardNear(2,30,-9,0,-12),false)
        T.eq(road.guardNear(2,3,0/0,0,-12),false)
    end)
    T.test("every ford bridge and locked landmark stays in the playable bounds",function()
        for _,r in {road.regions,road.seals} do
            for _,p in r do T.eq(road.inBounds(p.x,4,p.z),true) end
        end
        for _,x in road.bridges do T.eq(road.inBounds(x,3,0),true) end
        T.eq(road.inBounds(-120,4,20),false)
        T.eq(road.inBounds(5,-7,15),false)
    end)
    T.test("Orren can close postgame exploration without replaying the quest",function()
        local p=road.boatman
        T.eq(road.advance("Roam","Roam",0,0,10),nil)
        T.eq(road.advance("Roam","Roam",p.x,p.z,2),"End")
        T.eq(road.advance("Roam","Return",p.x,p.z,2),nil)
    end)
end
