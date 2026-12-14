import {createClient} from "npm:@supabase/supabase-js@2.120.0";
Deno.serve(async(req)=>{
const reply=(data:unknown,status=200)=>Response.json(data,{status});
if(req.method!=="POST")return reply({error:"Method not allowed"},405);
const key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
if(!key||req.headers.get("Authorization")!=="Bearer "+key)return reply({error:"Forbidden"},403);
const url=Deno.env.get("SUPABASE_URL");
if(!url)return reply({error:"Function configuration unavailable"},500);
const db=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
const {data,error}=await db.rpc("photo_retention_candidates");
if(error)return reply({error:"Candidate query failed"},500);
return reply({mode:"dry-run",eligible_in_batch:data.length,deleted:0,checked_at:new Date().toISOString()});
});
