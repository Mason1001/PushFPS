import os;os.environ.setdefault('VK_ICD_FILENAMES','/usr/share/vulkan/icd.d/lvp_icd.json')
import vulkan as V,numpy as np,struct
_i=V.vkCreateInstance(V.VkInstanceCreateInfo(pApplicationInfo=V.VkApplicationInfo(apiVersion=V.VK_MAKE_VERSION(1,3,0))),None)
pd=V.vkEnumeratePhysicalDevices(_i)[0]
dev=V.vkCreateDevice(pd,V.VkDeviceCreateInfo(queueCreateInfoCount=1,pQueueCreateInfos=[V.VkDeviceQueueCreateInfo(queueFamilyIndex=0,queueCount=1,pQueuePriorities=[1.0])],pEnabledFeatures=V.vkGetPhysicalDeviceFeatures(pd)),None)
Q=V.vkGetDeviceQueue(dev,0,0);mp=V.vkGetPhysicalDeviceMemoryProperties(pd)
cp=V.vkCreateCommandPool(dev,V.VkCommandPoolCreateInfo(flags=2,queueFamilyIndex=0),None)
def mem(req,fl):
    for i in range(mp.memoryTypeCount):
        if req.memoryTypeBits>>i&1 and mp.memoryTypes[i].propertyFlags&fl==fl:return V.vkAllocateMemory(dev,V.VkMemoryAllocateInfo(allocationSize=req.size,memoryTypeIndex=i),None)
def buf(n,us):
    b=V.vkCreateBuffer(dev,V.VkBufferCreateInfo(size=n,usage=us),None);m=mem(V.vkGetBufferMemoryRequirements(dev,b),6);V.vkBindBufferMemory(dev,b,m,0);return b,m,V.vkMapMemory(dev,m,0,n,0)
def run(f):
    c=V.vkAllocateCommandBuffers(dev,V.VkCommandBufferAllocateInfo(commandPool=cp,level=0,commandBufferCount=1))[0]
    V.vkBeginCommandBuffer(c,V.VkCommandBufferBeginInfo(flags=1));f(c);V.vkEndCommandBuffer(c)
    V.vkQueueSubmit(Q,1,[V.VkSubmitInfo(commandBufferCount=1,pCommandBuffers=[c])],V.VK_NULL_HANDLE);V.vkQueueWaitIdle(Q);V.vkFreeCommandBuffers(dev,cp,1,[c])
RNG=V.VkImageSubresourceRange(1,0,1,0,1)
class Tex:
    def __init__(s,w,h,ch=4):
        s.w,s.h,s.ch=w,h,ch;s.f=109 if ch==4 else 100
        s.i=V.vkCreateImage(dev,V.VkImageCreateInfo(imageType=1,format=s.f,extent=V.VkExtent3D(w,h,1),mipLevels=1,arrayLayers=1,samples=1,usage=1|2|4|8),None)
        s.m=mem(V.vkGetImageMemoryRequirements(dev,s.i),0);V.vkBindImageMemory(dev,s.i,s.m,0)
        s.v=V.vkCreateImageView(dev,V.VkImageViewCreateInfo(image=s.i,viewType=1,format=s.f,subresourceRange=RNG),None)
        run(lambda c:V.vkCmdPipelineBarrier(c,65536,65536,0,0,None,0,None,1,[V.VkImageMemoryBarrier(oldLayout=0,newLayout=1,image=s.i,subresourceRange=RNG,srcQueueFamilyIndex=0,dstQueueFamilyIndex=0)]))
        s.put(np.zeros((h,w,ch),np.float32))
    def _c(s):return [V.VkBufferImageCopy(imageSubresource=V.VkImageSubresourceLayers(1,0,0,1),imageExtent=V.VkExtent3D(s.w,s.h,1))]
    def put(s,a):
        a=np.ascontiguousarray(a,np.float32);b,m,p=buf(a.nbytes,3);p[:]=a.tobytes();run(lambda c:V.vkCmdCopyBufferToImage(c,b,s.i,1,1,s._c()));V.vkDestroyBuffer(dev,b,None);V.vkFreeMemory(dev,m,None)
    def get(s):
        n=s.w*s.h*s.ch*4;b,m,p=buf(n,3);run(lambda c:V.vkCmdCopyImageToBuffer(c,s.i,1,b,1,s._c()));a=np.frombuffer(bytes(p[:]),np.float32).reshape(s.h,s.w,s.ch).copy();V.vkDestroyBuffer(dev,b,None);V.vkFreeMemory(dev,m,None);return a
class Pass:
    def __init__(s,spv,ns,nu):
        raw=open(spv,'rb').read();code=raw;s.ns,s.nu=ns,nu
        mod=V.vkCreateShaderModule(dev,V.VkShaderModuleCreateInfo(codeSize=len(code),pCode=code),None)
        L=[V.VkDescriptorSetLayoutBinding(0,6,1,32)]+[V.VkDescriptorSetLayoutBinding(10+i,2,1,32) for i in range(ns)]+[V.VkDescriptorSetLayoutBinding(20+i,3,1,32) for i in range(nu)]
        s.l=V.vkCreateDescriptorSetLayout(dev,V.VkDescriptorSetLayoutCreateInfo(bindingCount=len(L),pBindings=L),None)
        s.pl=V.vkCreatePipelineLayout(dev,V.VkPipelineLayoutCreateInfo(setLayoutCount=1,pSetLayouts=[s.l]),None)
        nm=V.ffi.new('char[]',b'main');st=V.VkPipelineShaderStageCreateInfo(stage=32,module=mod,pName=nm);ci=V.VkComputePipelineCreateInfo(stage=st,layout=s.pl);s.p=V.vkCreateComputePipelines(dev,V.VK_NULL_HANDLE,1,[ci],None)[0]
        s.dp=V.vkCreateDescriptorPool(dev,V.VkDescriptorPoolCreateInfo(maxSets=1,poolSizeCount=3,pPoolSizes=[V.VkDescriptorPoolSize(6,1),V.VkDescriptorPoolSize(2,8),V.VkDescriptorPoolSize(3,4)]),None)
        s.s=V.vkAllocateDescriptorSets(dev,V.VkDescriptorSetAllocateInfo(descriptorPool=s.dp,descriptorSetCount=1,pSetLayouts=[s.l]))[0];s.cb=buf(256,16)
    def __call__(s,cb,srv,uav,gx,gy):
        s.cb[2][0:len(cb)]=cb
        W=[V.VkWriteDescriptorSet(dstSet=s.s,dstBinding=0,descriptorCount=1,descriptorType=6,pBufferInfo=[V.VkDescriptorBufferInfo(s.cb[0],0,256)])]
        for i,t in enumerate(srv):W.append(V.VkWriteDescriptorSet(dstSet=s.s,dstBinding=10+i,descriptorCount=1,descriptorType=2,pImageInfo=[V.VkDescriptorImageInfo(imageView=t.v,imageLayout=1)]))
        for i,t in enumerate(uav):W.append(V.VkWriteDescriptorSet(dstSet=s.s,dstBinding=20+i,descriptorCount=1,descriptorType=3,pImageInfo=[V.VkDescriptorImageInfo(imageView=t.v,imageLayout=1)]))
        V.vkUpdateDescriptorSets(dev,len(W),W,0,None)
        def f(c):
            V.vkCmdBindPipeline(c,1,s.p);V.vkCmdBindDescriptorSets(c,1,s.pl,0,1,[s.s],0,None);V.vkCmdDispatch(c,gx,gy,1)
        run(f)
